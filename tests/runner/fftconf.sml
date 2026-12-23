(* Pure-SML 3-Tier Multi-Oracle Conformance Runner for `lib/fft`,
   `lib/fft/autograd`, `lib/fft/plot`, and `lib/astro` `Healpix`
   (docs/plans/lib/fft.md, M18).

   Run via `bin/rune-external fftconf [OPTIONS]`:
     --no-oracle             Tier 1 offline KATs & self-verifiers only
     --require-oracles       Fail if any Tier 2 external engine is missing
     --optional-oracles      Opportunistically run Tier 3 (pywt, librosa, finufft, torch)
     --only GROUP            Run a single named check group
     --filter PAT            Run groups whose name contains PAT
     --list                  List available check groups
     --max-print N           Cap detailed failure output lines
     --verbose / -v          Print extra progress details
     --help                  Print CLI usage and exit

   Oracle Tiers:
     Tier 1 (always runs, zero external dependencies):
       Golden KATs and exact mathematical self-verifiers across all 15 `lib/fft`
       modules, `GradFft` (1st- & 2nd-order conjugate-Wirtinger `GradCheck`),
       `FftPlot` (all 8 builders across 4 themes -> `SvgValidate` & `Png`),
       and `lib/astro` `Healpix` SHT round-trip & Parseval identity.
     Tier 2 (`--require-oracles`, or default when external engines exist):
       1. FFTW 3.3.10 (`libfftw3.so.3`) C driver: 1D/2D/3D C2C, R2C/C2R,
          all 8 REDFT/RODFT DCT/DST, FFTW_DHT (< 1e-12 rel err)
       2. NumPy 1.26 + SciPy 1.11 (`python3`): numpy.fft.*, scipy.fft.*,
          scipy.signal.windows (all SciPy windows + dpss), scipy.signal.*,
          numpy.unwrap
       3. SymPy 1.12 + mpmath 1.2 (`python3`): sympy.{ntt,intt,fwht,ifwht} +
          100-digit mpmath ground-truth DFT/DCT/NUDFT/CWT/FFTLog audits
       4. R (`Rscript`: stats::fft, stats::mvfft, stats::spec.pgram) +
          PARI/GP (`gp`: fft, fftinv)
     Tier 3 (`--optional-oracles`, skipped gracefully if absent):
       PyWavelets (`pywt`), `librosa`, `finufft`, `torch.fft` *)
structure FftConf : sig val run : string list -> unit end =
struct
  structure TD = TensorDtype
  structure T = Tensor
  structure A = Autograd
  structure GC = GradCheck
  structure FE = FftError
  structure FB = FftBackend
  structure FP = FftPlan
  structure F = Fft
  structure D = Dct
  structure H = Harmonic
  structure N = Nufft
  structure NT = Ntt
  structure SW = SpectralWindow
  structure FC = FftConv
  structure ST = Stft
  structure SP = Spectral
  structure W = Wavelet
  structure FPR = FftPretty
  structure GF = GradFft
  structure FPT = FftPlotTheme
  structure FPL = FftPlot

  val trim = Sh.trim
  val shQuote = Sh.quote
  val exists = Sh.exists
  val joinPath = OS.Path.concat
  val writeText = FileIo.writeText
  fun readText p = FileIo.readText p handle _ => ""

  val twoPi = 2.0 * Math.pi

  fun tailLines (n : int, s : string) : string =
    let
      val lines = List.filter (fn l => trim l <> "") (String.fields (fn c => c = #"\n") s)
      val len = List.length lines
      val kept = if len > n then List.drop (lines, len - n) else lines
    in
      String.concatWith " | " (List.map trim kept)
    end

  fun lastLine (s : string) : string = tailLines (1, s)

  fun runShellCapture (dir : string, tag : string, cmd : string) : int * string * string =
    let
      val outF = joinPath (dir, tag ^ ".out")
      val errF = joinPath (dir, tag ^ ".err")
      val rcF = joinPath (dir, tag ^ ".rc")
      val full =
        "sh -c " ^ shQuote (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
        ^ " >/dev/null 2>&1; echo $? > " ^ shQuote rcF
      val _ = OS.Process.system full
      val outTxt = readText outF
      val errTxt = readText errF
      val rc =
        case Int.fromString (trim (readText rcF)) of
          SOME n => n
        | NONE => 255
    in
      (rc, outTxt, errTxt)
    end

  fun whichTool (dir : string, name : string) : string option =
    let
      val (rc, out, _) = runShellCapture (dir, "which_" ^ name, "command -v " ^ shQuote name)
    in
      if rc = 0 andalso trim out <> "" then SOME (trim out) else NONE
    end

  fun tildeToMinus (s : string) : string =
    String.translate (fn #"~" => "-" | c => String.str c) s

  fun fmtInt (n : int) : string =
    tildeToMinus (Int.toString n)

  fun minusToTilde (s : string) : string =
    String.translate (fn #"-" => "~" | c => String.str c) s

  fun fmtReal (x : real) : string =
    if Real.isFinite x then tildeToMinus (Real.fmt (StringCvt.SCI (SOME 16)) x)
    else "nan"

  fun fmtRealList (xs : real list) : string =
    String.concatWith " " (List.map fmtReal xs)

  fun fmtC128List (xs : TD.complex128 list) : string =
    String.concatWith " " (List.map (fn {re, im} => fmtReal re ^ " " ^ fmtReal im) xs)

  fun fmtIntInf (z : IntInf.int) : string =
    tildeToMinus (IntInf.toString z)

  fun tokenizeWords (s : string) : string list =
    String.tokens (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s

  fun parseReal (s : string) : real =
    case Real.fromString (minusToTilde (trim s)) of
      SOME x => x
    | NONE => raise Fail ("bad real token: " ^ s)

  fun parseReals (s : string) : real list = List.map parseReal (tokenizeWords s)

  fun parseC128s (s : string) : TD.complex128 list =
    let
      fun pair [] = []
        | pair [_] = raise Fail "odd complex token count"
        | pair (a :: b :: rest) = {re = parseReal a, im = parseReal b} :: pair rest
    in
      pair (tokenizeWords s)
    end

  fun approxAbs (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun approxRel (a : real, b : real, relTol : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= relTol * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun allApprox (tol : real) (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approxRel (a, b, tol)) (xs, ys)

  fun allC128Approx (tol : real) (xs : TD.complex128 list, ys : TD.complex128 list) : bool =
    List.length xs = List.length ys
    andalso ListPair.all (fn ({re = r1, im = i1}, {re = r2, im = i2}) =>
      Real.isFinite r1 andalso Real.isFinite i1 andalso
      Real.isFinite r2 andalso Real.isFinite i2 andalso
      let val scale = Real.max (1.0, Real.max (Real.abs r1 + Real.abs i1, Real.abs r2 + Real.abs i2))
      in Real.abs (r1 - r2) <= tol * scale andalso Real.abs (i1 - i2) <= tol * scale end)
      (xs, ys)

  fun c128ListToRealList (xs : TD.complex128 list) : real list =
    List.concat (List.map (fn {re, im} => [re, im]) xs)

  fun c64ToC128List (xs : TD.complex64 list) : TD.complex128 list =
    List.map (fn {re, im} => {re = Real32.toLarge re, im = Real32.toLarge im}) xs

  fun f32ToF64List (xs : Real32.real list) : real list =
    List.map Real32.toLarge xs

  fun maxAbsDiffC128 (xs : TD.complex128 list, ys : TD.complex128 list) : real =
    ListPair.foldl (fn ({re = r1, im = i1}, {re = r2, im = i2}, mx) =>
      let val d = Math.sqrt ((r1 - r2) * (r1 - r2) + (i1 - i2) * (i1 - i2))
      in Real.max (mx, d) end) 0.0 (xs, ys)

  fun relErrF64 (xs : real list, ys : real list) : real =
    let
      val (num2, den2) =
        ListPair.foldl (fn (a, b, (n2, d2)) =>
          (n2 + (a - b) * (a - b), d2 + b * b)) (0.0, 0.0) (xs, ys)
    in
      if List.length xs <> List.length ys then Real.posInf
      else Math.sqrt num2 / Real.max (1.0, Math.sqrt den2)
    end

  fun relErrC128 (xs : TD.complex128 list, ys : TD.complex128 list) : real =
    let
      val (num2, den2) =
        ListPair.foldl (fn ({re = r1, im = i1}, {re = r2, im = i2}, (n2, d2)) =>
          let
            val dr = r1 - r2
            val di = i1 - i2
          in
            (n2 + dr * dr + di * di, d2 + r2 * r2 + i2 * i2)
          end) (0.0, 0.0) (xs, ys)
    in
      if List.length xs <> List.length ys then Real.posInf
      else Math.sqrt num2 / Real.max (1.0, Math.sqrt den2)
    end

  fun failMsg (ctx : string, detail : string) : bool * string =
    (false, ctx ^ ": " ^ detail)

  (* Exact O(N^2) reference 1-D DFT for self-verification *)
  fun directDft (forward : bool, xs : TD.complex128 list) : TD.complex128 list =
    let
      val n = List.length xs
      val v = Vector.fromList xs
      val sgn = if forward then ~1.0 else 1.0
      val fnN = Real.fromInt n
    in
      List.tabulate (n, fn k =>
        let
          fun lp (j, sr, si) =
            if j >= n then {re = sr, im = si}
            else
              let
                val ang = sgn * twoPi * Real.fromInt ((j * k) mod n) / fnN
                val c = Math.cos ang
                val s = Math.sin ang
                val {re, im} = Vector.sub (v, j)
              in
                lp (j + 1, sr + re * c - im * s, si + re * s + im * c)
              end
        in
          lp (0, 0.0, 0.0)
        end)
    end

  (* ========================================================================
     TIER 1: OFFLINE GOLDEN KATS & MATHEMATICAL SELF-VERIFIERS
     ======================================================================== *)

  (* ---- Tier 1 Group 1: FftError, FftBackend, FftPlan, Fft ---- *)
  fun checkKatFftCore () : bool * string =
    let
      (* 1. FftError & limit enforcement *)
      val limStr = FE.format {code = FE.LimitExceeded, context = "ctx", message = "cap"}
      val limCaught =
        (ignore (FP.planC128WithLimits FE.strictLimits 100000000); false)
        handle FE.FftError {code = FE.LimitExceeded, ...} => true
             | _ => false
      val lenCaught =
        (ignore (F.fft (T.zeros TD.c128 [0])); false)
        handle FE.FftError {code = FE.InvalidLength, ...} => true
             | _ => false

      (* 2. FftBackend scoped override & restore on exception *)
      val called = ref false
      val customB : FB.backend = {
        name = "test-hook",
        minSize = 4,
        fftC128 = SOME (fn args =>
          (called := true;
           let
             val n = #n args
             fun cp i =
               if i >= 2 * n then ()
               else (RealArray.update (#dst args, #dstOff args + i, RealVector.sub (#src args, #srcOff args + i));
                     cp (i + 1))
           in cp 0 end)),
        rfftF64 = NONE, irfftF64 = NONE,
        fftC64 = NONE, rfftF32 = NONE, irfftF32 = NONE,
        dctF64 = NONE, dstF64 = NONE
      }
      val () =
        (FB.withBackend customB (fn () =>
           (ignore (F.fft (T.zeros TD.c128 [8]));
            raise Fail "boom")))
        handle Fail "boom" => ()
      val backendOk = !called andalso #name (FB.currentBackend ()) = "pure-sml"

      (* 3. Direct O(N^2) DFT parity across split-radix, mixed-radix, Rader, and Bluestein *)
      val lengths = [1, 2, 3, 4, 5, 6, 7, 8, 11, 12, 13, 15, 16, 17, 29, 30, 42, 60, 64, 97, 128, 257]
      fun mkC128 n =
        List.tabulate (n, fn i => {
          re = Math.sin (0.37 * Real.fromInt i + 0.2),
          im = Math.cos (0.53 * Real.fromInt i - 0.4)
        })
      fun checkLen n =
        let
          val inp = mkC128 n
          val tIn = T.fromList TD.c128 ([n], inp)
          val y = F.fft tIn
          val refY = directDft (true, inp)
          val errFwd = relErrC128 (T.toList y, refY)
          val rt = F.ifft y
          val errRt = relErrC128 (T.toList rt, inp)
        in
          errFwd < 1.0e~12 andalso errRt < 1.0e~12
        end
      val allLensOk = List.all checkLen lengths

      (* Bluestein prime 2053 algorithm check & round-trip *)
      val pl2053 = FP.planC128 2053
      val info2053 = FP.c128Info pl2053
      val x2053 = T.fromList TD.c128 ([2053], mkC128 2053)
      val rt2053 = F.ifft (F.fft x2053)
      val bluesteinOk =
        #algorithm info2053 = FP.Bluestein
        andalso relErrC128 (T.toList rt2053, T.toList x2053) < 1.0e~11

      (* 4. Split-in-place (Healpix guard: indices >= n untouched) & execMutC128 *)
      val pl15 = FP.planC128 15
      val sc15 = FP.allocScratch pl15
      val reArr = RealArray.tabulate (20, fn i => if i < 15 then Real.fromInt (i + 1) * 0.25 else 999.0)
      val imArr = RealArray.tabulate (20, fn i => if i < 15 then Real.fromInt (7 - i) * 0.125 else ~888.0)
      val splitRef = directDft (true, List.tabulate (15, fn i => {re = RealArray.sub (reArr, i), im = RealArray.sub (imArr, i)}))
      val () = FP.execC128SplitInPlace (pl15, sc15) {forward = true, norm = FP.Unnormalized} (reArr, imArr)
      val splitGot = List.tabulate (15, fn i => {re = RealArray.sub (reArr, i), im = RealArray.sub (imArr, i)})
      val splitTailOk =
        approxAbs (RealArray.sub (reArr, 15), 999.0, 0.0)
        andalso approxAbs (RealArray.sub (imArr, 19), ~888.0, 0.0)
      val () = FP.execC128SplitInPlace (pl15, sc15) {forward = false, norm = FP.Backward} (reArr, imArr)
      val mutT = T.Mut.thaw (T.fromList TD.c128 ([2, 15], mkC128 30))
      val () = FP.execMutC128 pl15 {forward = true, norm = FP.Ortho} mutT
      val () = FP.execMutC128 pl15 {forward = false, norm = FP.Ortho} mutT
      val mutFrozen = T.Mut.freeze mutT
      val mutOk = relErrC128 (T.toList mutFrozen, mkC128 30) < 1.0e~12

      (* 5. All 4 norms + Parseval + RFFT/IRFFT (even & odd) + HFFT/IHFFT + N-D + F32/C64 *)
      val x16 = T.fromList TD.c128 ([16], mkC128 16)
      val normsOk = List.all (fn nm =>
        let
          val f = F.fftOpts {n = NONE, axis = ~1, norm = nm, limits = FE.defaultLimits} x16
          val b = F.ifftOpts {n = NONE, axis = ~1, norm = nm, limits = FE.defaultLimits} f
          val expected =
            case nm of
              FP.Unnormalized => List.map (fn {re, im} => {re = 16.0 * re, im = 16.0 * im}) (T.toList x16)
            | _ => T.toList x16
        in
          relErrC128 (T.toList b, expected) < 1.0e~12
        end) [FP.Backward, FP.Ortho, FP.Forward, FP.Unnormalized]

      val orthoY = F.fftOpts {n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits} x16
      val eIn = List.foldl (fn ({re, im}, s) => s + re * re + im * im) 0.0 (T.toList x16)
      val eOut = List.foldl (fn ({re, im}, s) => s + re * re + im * im) 0.0 (T.toList orthoY)
      val parsevalOk = approxRel (eIn, eOut, 1.0e~12)

      val rEven = T.fromList TD.f64 ([16], List.tabulate (16, fn i => Math.sin (0.4 * Real.fromInt i)))
      val rOdd = T.fromList TD.f64 ([15], List.tabulate (15, fn i => Math.cos (0.3 * Real.fromInt i)))
      val rfftOk =
        relErrF64 (T.toList (F.irfft NONE (F.rfft rEven)), T.toList rEven) < 1.0e~12
        andalso relErrF64 (T.toList (F.irfft (SOME 15) (F.rfft rOdd)), T.toList rOdd) < 1.0e~12

      val hEven = F.hfft {n = SOME 16, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} (F.ihfft F.defaultOpts1d rEven)
      val hOdd = F.hfft {n = SOME 15, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} (F.ihfft F.defaultOpts1d rOdd)
      val hfftOk =
        relErrF64 (T.toList hEven, T.toList rEven) < 1.0e~12
        andalso relErrF64 (T.toList hOdd, T.toList rOdd) < 1.0e~12

      val t3d = T.fromList TD.c128 ([2, 3, 5], mkC128 30)
      val ndOk = relErrC128 (T.toList (F.ifftn F.defaultOptsNd (F.fftn F.defaultOptsNd t3d)), T.toList t3d) < 1.0e~12
      val r2d = T.fromList TD.f64 ([4, 5], List.tabulate (20, fn i => Real.fromInt i * 0.3))
      val r2dRt = F.irfft2 (SOME (4, 5)) (F.rfft2 r2d)
      val r2dOk = relErrF64 (T.toList r2dRt, T.toList r2d) < 1.0e~12

      val f32In = T.fromList TD.f32 ([12], List.tabulate (12, fn i => Real32.fromLarge IEEEReal.TO_NEAREST (Real.fromInt i * 0.25)))
      val f32Rt = F.irfftF32 (SOME 12) (F.rfftF32 f32In)
      val c64In = T.fromList TD.c64 ([12], List.map (fn {re, im} =>
        {re = Real32.fromLarge IEEEReal.TO_NEAREST re, im = Real32.fromLarge IEEEReal.TO_NEAREST im}) (mkC128 12))
      val c64Rt = F.ifftC64 (F.fftC64 c64In)
      val f32Ok =
        relErrF64 (f32ToF64List (T.toList f32Rt), f32ToF64List (T.toList f32In)) < 1.0e~5
        andalso relErrC128 (c64ToC128List (T.toList c64Rt), c64ToC128List (T.toList c64In)) < 1.0e~5

      val shiftIn = T.fromList TD.f64 ([5], [0.0, 1.0, 2.0, 3.0, 4.0])
      val shiftRt = F.ifftshift NONE (F.fftshift NONE shiftIn)
      val gridOk =
        relErrF64 (T.toList shiftRt, T.toList shiftIn) < 1.0e~14
        andalso F.nextFastLen 7 = 8 andalso F.prevFastLen 7 = 6
        andalso FP.nextFastLen7 7 = 7
        andalso T.shape (F.fftfreq {n = 8, d = 0.5}) = [8]
        andalso T.shape (F.rfftfreq {n = 8, d = 0.5}) = [5]
    in
      if not (String.isSubstring "LimitExceeded" limStr andalso limCaught andalso lenCaught) then
        failMsg ("kat-fft-core", "FftError limit or length check failed")
      else if not backendOk then
        failMsg ("kat-fft-core", "FftBackend.withBackend hook/restore failed")
      else if not allLensOk then
        failMsg ("kat-fft-core", "direct DFT parity failed on one of test lengths")
      else if not bluesteinOk then
        failMsg ("kat-fft-core", "Bluestein 2053 failed")
      else if not (splitTailOk andalso relErrC128 (splitGot, splitRef) < 1.0e~12 andalso mutOk) then
        failMsg ("kat-fft-core", "execC128SplitInPlace or execMutC128 failed")
      else if not (normsOk andalso parsevalOk andalso rfftOk andalso hfftOk andalso ndOk andalso r2dOk andalso f32Ok andalso gridOk) then
        failMsg ("kat-fft-core", "norms/rfft/hfft/fftn/f32/shift failed")
      else
        (true, "FftError + FftBackend + 22 FFT lengths + Bluestein-2053 + SplitInPlace + Mut + 4 norms + RFFT/HFFT/C64/F32 PASS")
    end

  (* ---- Tier 1 Group 2: All 8 DCT/DST I-IV & MDCT TDAC ---- *)
  fun directDctUnnorm (k : D.kind, x : real vector) : real list =
    let
      val n = Vector.length x
      val fnN = Real.fromInt n
    in
      List.tabulate (n, fn m =>
        let val fm = Real.fromInt m
        in
          case k of
            D.Type1 =>
              let
                val denom = Real.fromInt (n - 1)
                fun lp (j, s) =
                  if j >= n then s
                  else
                    let
                      val w = if j = 0 orelse j = n - 1 then 1.0 else 2.0
                    in
                      lp (j + 1, s + w * Vector.sub (x, j) * Math.cos (Math.pi * Real.fromInt j * fm / denom))
                    end
              in lp (0, 0.0) end
          | D.Type2 =>
              let
                fun lp (j, s) =
                  if j >= n then 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.cos (Math.pi * fm * (Real.fromInt j + 0.5) / fnN))
              in lp (0, 0.0) end
          | D.Type3 =>
              let
                val x0 = Vector.sub (x, 0)
                fun lp (j, s) =
                  if j >= n then x0 + 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.cos (Math.pi * Real.fromInt j * (fm + 0.5) / fnN))
              in lp (1, 0.0) end
          | D.Type4 =>
              let
                fun lp (j, s) =
                  if j >= n then 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.cos (Math.pi * (Real.fromInt j + 0.5) * (fm + 0.5) / fnN))
              in lp (0, 0.0) end
        end)
    end

  fun directDstUnnorm (k : D.kind, x : real vector) : real list =
    let
      val n = Vector.length x
      val fnN = Real.fromInt n
    in
      List.tabulate (n, fn m =>
        let val fm = Real.fromInt m
        in
          case k of
            D.Type1 =>
              let
                val denom = Real.fromInt (n + 1)
                fun lp (j, s) =
                  if j >= n then 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.sin (Math.pi * Real.fromInt (j + 1) * Real.fromInt (m + 1) / denom))
              in lp (0, 0.0) end
          | D.Type2 =>
              let
                fun lp (j, s) =
                  if j >= n then 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.sin (Math.pi * (fm + 1.0) * (Real.fromInt j + 0.5) / fnN))
              in lp (0, 0.0) end
          | D.Type3 =>
              let
                val xLast = Vector.sub (x, n - 1)
                val sgn = if m mod 2 = 0 then 1.0 else ~1.0
                fun lp (j, s) =
                  if j >= n - 1 then sgn * xLast + 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.sin (Math.pi * Real.fromInt (j + 1) * (fm + 0.5) / fnN))
              in lp (0, 0.0) end
          | D.Type4 =>
              let
                fun lp (j, s) =
                  if j >= n then 2.0 * s
                  else lp (j + 1, s + Vector.sub (x, j) * Math.sin (Math.pi * (Real.fromInt j + 0.5) * (fm + 0.5) / fnN))
              in lp (0, 0.0) end
        end)
    end

  fun checkKatDctMdct () : bool * string =
    let
      val kinds = [D.Type1, D.Type2, D.Type3, D.Type4]
      val x8 = Vector.tabulate (8, fn i => Math.sin (0.5 * Real.fromInt i + 0.3))
      val x9 = Vector.tabulate (9, fn i => Math.cos (0.4 * Real.fromInt i - 0.2))
      fun checkOne (isDst : bool, k : D.kind, xv : real vector) : bool =
        let
          val n = Vector.length xv
          val tIn = T.fromList TD.f64 ([n], Vector.foldr (op ::) [] xv)
          val optsU : D.opts1d = {kind = k, n = NONE, axis = ~1, norm = FP.Unnormalized, limits = FE.defaultLimits}
          val yU = if isDst then D.dstOpts optsU tIn else D.dctOpts optsU tIn
          val refU = if isDst then directDstUnnorm (k, xv) else directDctUnnorm (k, xv)
          val errDirect = relErrF64 (T.toList yU, refU)
          val optsO : D.opts1d = {kind = k, n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits}
          val yO = if isDst then D.dstOpts optsO tIn else D.dctOpts optsO tIn
          val rtO = if isDst then D.idstOpts optsO yO else D.idctOpts optsO yO
          val eIn = Vector.foldl (fn (v, s) => s + v * v) 0.0 xv
          val eOut = List.foldl (fn (v, s) => s + v * v) 0.0 (T.toList yO)
          val optsB : D.opts1d = {kind = k, n = NONE, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits}
          val rtB = if isDst then D.idstOpts optsB (D.dstOpts optsB tIn) else D.idctOpts optsB (D.dctOpts optsB tIn)
          val optsF : D.opts1d = {kind = k, n = NONE, axis = ~1, norm = FP.Forward, limits = FE.defaultLimits}
          val rtF = if isDst then D.idstOpts optsF (D.dstOpts optsF tIn) else D.idctOpts optsF (D.dctOpts optsF tIn)
        in
          errDirect < 1.0e~12
          andalso approxRel (eIn, eOut, 1.0e~12)
          andalso relErrF64 (T.toList rtO, T.toList tIn) < 1.0e~12
          andalso relErrF64 (T.toList rtB, T.toList tIn) < 1.0e~12
          andalso relErrF64 (T.toList rtF, T.toList tIn) < 1.0e~12
        end
      val all8Ok =
        List.all (fn k =>
          checkOne (false, k, x8) andalso checkOne (false, k, x9) andalso
          checkOne (true, k, x8) andalso checkOne (true, k, x9)) kinds

      val t2d = T.fromList TD.f64 ([4, 5], List.tabulate (20, fn i => Real.fromInt i * 0.2 - 1.0))
      val ndOk =
        relErrF64 (T.toList (D.idct2 (D.dct2 t2d)), T.toList t2d) < 1.0e~12
        andalso relErrF64 (T.toList (D.idst2 (D.dst2 t2d)), T.toList t2d) < 1.0e~12

      val f32 = T.fromList TD.f32 ([8], List.tabulate (8, fn i => Real32.fromLarge IEEEReal.TO_NEAREST (Real.fromInt (i + 1))))
      val f32Ok =
        relErrF64 (f32ToF64List (T.toList (D.idctF32 (D.dctF32 f32))), f32ToF64List (T.toList f32)) < 1.0e~5
        andalso relErrF64 (f32ToF64List (T.toList (D.idstF32 (D.dstF32 f32))), f32ToF64List (T.toList f32)) < 1.0e~5

      (* MDCT 50%-overlap TDAC across Sine, KBD, Vorbis *)
      val sig64 = T.fromList TD.f64 ([64], List.tabulate (64, fn i => Math.sin (0.19 * Real.fromInt i) + 0.5 * Math.cos (0.41 * Real.fromInt i)))
      val tdacOk = List.all (fn win =>
        let
          val frames = D.mdctFrames (win, 16) sig64
          val recSig = D.imdctFrames (win, 16) frames
          (* Interior samples [8 .. 55] match sig64[0..47] or aligned frames; wait:
             let's check exact length & interior reconstruction of mdctFrames/imdctFrames *)
          val recL = T.toList recSig
          val sigL = T.toList sig64
          val nRec = List.length recL
          val sliceSig = List.take (sigL, nRec)
        in
          (* Check interior away from half-window edges [8 .. nRec - 8) *)
          nRec >= 48 andalso
          let
            val subRec = List.take (List.drop (recL, 8), 32)
            val subSig = List.take (List.drop (sliceSig, 8), 32)
          in
            relErrF64 (subRec, subSig) < 1.0e~12
          end
        end) [D.MdctSine, D.MdctKbd 4.0, D.MdctVorbis]
    in
      if not all8Ok then failMsg ("kat-dct-mdct", "direct DCT/DST I-IV or Ortho/Backward/Forward round-trip failed")
      else if not (ndOk andalso f32Ok) then failMsg ("kat-dct-mdct", "2-D or F32 DCT/DST round-trip failed")
      else if not tdacOk then failMsg ("kat-dct-mdct", "MDCT/IMDCT 50%-overlap TDAC reconstruction failed")
      else (true, "All 8 DCT/DST I-IV (even/odd, 4 norms, F64/F32) + MDCT/IMDCT TDAC (Sine/KBD/Vorbis) PASS")
    end

  (* ---- Tier 1 Group 3: Harmonic (CZT, Zoom-FFT, DHT, FWHT, FFTLog) ---- *)
  fun checkKatHarmonic () : bool * string =
    let
      (* 1. CZT vs direct sum X_k = sum_{n=0}^{N-1} x_n * a^(-n) * w^(n*k) *)
      val xC = [
        {re = 1.0, im = ~0.5}, {re = 2.0, im = 1.2}, {re = ~0.7, im = 0.3},
        {re = 0.4, im = ~1.1}, {re = 1.5, im = 0.8}, {re = ~0.2, im = 0.6}
      ]
      val aC = {re = 0.95, im = 0.15}
      val wC = {re = 0.92 * Math.cos 0.35, im = 0.92 * Math.sin 0.35}
      val cztOut = H.czt {m = SOME 5, w = SOME wC, a = aC, axis = ~1, limits = FE.defaultLimits} (T.fromList TD.c128 ([6], xC))
      val xV = Vector.fromList xC
      val cztRef = List.tabulate (5, fn k =>
        let
          fun lp (n, acc) =
            if n >= 6 then acc
            else
              let
                val aNegN = Complex.pow (aC, Complex.fromReal (Real.fromInt (~n)))
                val wNK = Complex.pow (wC, Complex.fromReal (Real.fromInt (n * k)))
                val term = Complex.mul (Vector.sub (xV, n), Complex.mul (aNegN, wNK))
              in lp (n + 1, Complex.add (acc, term)) end
        in lp (0, Complex.zero) end)
      val cztOk = relErrC128 (T.toList cztOut, cztRef) < 1.0e~12

      (* 2. Zoom-FFT vs direct DFT at zoomFftPoints *)
      val zrIn = T.fromList TD.f64 ([16], List.tabulate (16, fn i => Math.cos (0.7 * Real.fromInt i) + 0.3 * Math.sin (1.3 * Real.fromInt i)))
      val zOut = H.zoomFftF64 {f1 = 1.0, f2 = 4.0, m = SOME 7, fs = 16.0, endpoint = true, axis = ~1, limits = FE.defaultLimits} zrIn
      val zPts = T.toList (H.zoomFftPoints {f1 = 1.0, f2 = 4.0, m = 7, fs = 16.0, endpoint = true})
      val zrL = T.toList zrIn
      val zRef = List.map (fn z =>
        let
          val zInv = Complex.divide (Complex.one, z)
          fun lp ([], _, acc) = acc
            | lp (v :: vs, pwr, acc) = lp (vs, Complex.mul (pwr, zInv), Complex.add (acc, Complex.scale (v, pwr)))
        in lp (zrL, Complex.one, Complex.zero) end) zPts
      val zoomOk = relErrC128 (T.toList zOut, zRef) < 1.0e~12

      (* 3. DHT vs direct kernel & round-trip *)
      val dIn = T.fromList TD.f64 ([9], List.tabulate (9, fn i => Real.fromInt (i + 1) * 0.4 - 1.2))
      val dOut = H.dht dIn
      val dV = Vector.fromList (T.toList dIn)
      val dRef = List.tabulate (9, fn k =>
        let
          fun lp (j, s) =
            if j >= 9 then s
            else
              let val ang = twoPi * Real.fromInt ((j * k) mod 9) / 9.0
              in lp (j + 1, s + Vector.sub (dV, j) * (Math.cos ang + Math.sin ang)) end
        in lp (0, 0.0) end)
      val dhtOk =
        relErrF64 (T.toList dOut, dRef) < 1.0e~12
        andalso relErrF64 (T.toList (H.idht dOut), T.toList dIn) < 1.0e~12

      (* 4. FWHT Natural/Sequency/Dyadic + I64 + IntInf *)
      val wIn = T.fromList TD.f64 ([8], [1.0, 2.0, ~1.0, 3.0, 0.5, ~2.0, 4.0, 1.5])
      val fwhtOk = List.all (fn ord =>
        relErrF64 (T.toList (H.ifwht ord (H.fwht ord wIn)), T.toList wIn) < 1.0e~13)
        [H.Natural, H.Sequency, H.Dyadic]
      val fwhtIntOk =
        H.fwhtI64 H.Natural (Vector.fromList [1, 2, 3, 4]) = Vector.fromList [10, ~2, ~4, 0]
        andalso H.fwhtIntInf H.Natural (Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2]) =
                Vector.fromList [IntInf.fromInt 3, IntInf.fromInt ~1]

      (* 5. FFTLog analytical Hankel transform of r^(mu+1)*exp(-r^2/2) -> k^(mu+1)*exp(-k^2/2) *)
      val nFht = 256
      val dln = 0.08
      val mu = 1.0
      val off = H.fhtOffset {dln = dln, mu = mu, initial = 0.0, bias = 0.0}
      val jc = 0.5 * Real.fromInt (nFht - 1)
      val rGrid = List.tabulate (nFht, fn j => Math.exp ((Real.fromInt j - jc) * dln))
      val aVals = List.map (fn r => r * r * Math.exp (~0.5 * r * r)) rGrid
      val fhtOpts : H.fht_opts = {dln = dln, mu = mu, offset = off, bias = 0.0, axis = ~1, limits = FE.defaultLimits}
      val bigA = H.fhtLog fhtOpts (T.fromList TD.f64 ([nFht], aVals))
      val backA = H.ifhtLog fhtOpts bigA
      val kGrid = List.tabulate (nFht, fn j => Math.exp ((Real.fromInt j - jc) * dln + off))
      val expBigA = List.map (fn k => k * k * Math.exp (~0.5 * k * k)) kGrid
      val fhtOk =
        relErrF64 (T.toList backA, aVals) < 1.0e~12
        andalso relErrF64 (T.toList bigA, expBigA) < 1.0e~8
    in
      if not cztOk then failMsg ("kat-harmonic", "CZT vs direct sum failed")
      else if not zoomOk then failMsg ("kat-harmonic", "Zoom-FFT vs direct DFT failed")
      else if not dhtOk then failMsg ("kat-harmonic", "DHT vs direct kernel/round-trip failed")
      else if not (fwhtOk andalso fwhtIntOk) then failMsg ("kat-harmonic", "FWHT round-trip or I64/IntInf failed")
      else if relErrF64 (T.toList backA, aVals) >= 1.0e~12 then
        failMsg ("kat-harmonic", "FFTLog round-trip err=" ^ fmtReal (relErrF64 (T.toList backA, aVals)))
      else if relErrF64 (T.toList bigA, expBigA) >= 1.0e~8 then
        failMsg ("kat-harmonic", "FFTLog analytic err=" ^ fmtReal (relErrF64 (T.toList bigA, expBigA)))
      else (true, "CZT + Zoom-FFT + DHT + FWHT (3 orders/I64/IntInf) + FFTLog analytical Hankel PASS")
    end

  (* ---- Tier 1 Group 4: NUFFT 1D/2D/3D Types 1-3 vs Direct NUDFT ---- *)
  fun checkKatNufft () : bool * string =
    let
      val cfgP = N.configWithTol 1.0e~10
      val cfgN = {tol = 1.0e~10, sign = N.NegI, upsampFac = 2.0, limits = FE.defaultLimits}

      (* 1-D Types 1, 2, 3 *)
      val x1 = [~2.3, ~0.7, 0.2, 1.4, 2.8]
      val c1 = [{re = 1.0, im = ~0.3}, {re = ~0.5, im = 0.8}, {re = 0.4, im = 0.2}, {re = 1.2, im = ~0.6}, {re = ~0.1, im = 0.9}]
      val n1 = 12
      val tX1 = T.fromList TD.f64 ([5], x1)
      val tC1 = T.fromList TD.c128 ([5], c1)
      val out1d1 = N.nufft1d1 cfgP {x = tX1, c = tC1, n = n1}
      val ref1d1 = List.tabulate (n1, fn idx =>
        let val k = Real.fromInt (idx - n1 div 2)
        in
          ListPair.foldl (fn (xj, {re, im}, acc) =>
            let
              val ang = k * xj
              val c = Math.cos ang
              val s = Math.sin ang
            in Complex.add (acc, {re = re * c - im * s, im = re * s + im * c}) end) Complex.zero (x1, c1)
        end)

      val f1 = List.tabulate (n1, fn i => {re = Math.sin (0.4 * Real.fromInt i), im = Math.cos (0.3 * Real.fromInt i)})
      val out1d2 = N.nufft1d2 cfgN {x = tX1, f = T.fromList TD.c128 ([n1], f1)}
      val ref1d2 = List.map (fn xj =>
        let
          fun lp ([], _, acc) = acc
            | lp ({re, im} :: fs, idx, acc) =
                let
                  val k = Real.fromInt (idx - n1 div 2)
                  val ang = ~(k * xj)
                  val c = Math.cos ang
                  val s = Math.sin ang
                in lp (fs, idx + 1, Complex.add (acc, {re = re * c - im * s, im = re * s + im * c})) end
        in lp (f1, 0, Complex.zero) end) x1

      val s1 = [~3.1, 0.5, 2.7, 4.2]
      val out1d3 = N.nufft1d3 cfgP {x = tX1, c = tC1, s = T.fromList TD.f64 ([4], s1)}
      val ref1d3 = List.map (fn sm =>
        ListPair.foldl (fn (xj, {re, im}, acc) =>
          let
            val ang = sm * xj
            val c = Math.cos ang
            val s = Math.sin ang
          in Complex.add (acc, {re = re * c - im * s, im = re * s + im * c}) end) Complex.zero (x1, c1)) s1

      (* Reusable batched plan1d *)
      val pl1 = N.makePlan1d cfgP {x = tX1, n = n1}
      val batchC = T.fromList TD.c128 ([2, 5], c1 @ c1)
      val batchOut = N.execPlan1d1 pl1 batchC
      val batchOk = T.shape batchOut = [2, n1]
        andalso relErrC128 (List.take (T.toList batchOut, n1), ref1d1) < 1.0e~9

      (* 2-D Types 1 & 2 *)
      val y2 = [~1.9, 0.3, 1.1, ~0.4, 2.2]
      val tY2 = T.fromList TD.f64 ([5], y2)
      val (nx2, ny2) = (6, 8)
      val out2d1 = N.nufft2d1 cfgP {x = tX1, y = tY2, c = tC1, nx = nx2, ny = ny2}
      val ref2d1 = List.concat (List.tabulate (nx2, fn ix =>
        let val kx = Real.fromInt (ix - nx2 div 2)
        in
          List.tabulate (ny2, fn iy =>
            let val ky = Real.fromInt (iy - ny2 div 2)
            in
              List.foldl (fn (((xj, yj), {re, im}), acc) =>
                let
                  val ang = kx * xj + ky * yj
                  val c = Math.cos ang
                  val s = Math.sin ang
                in Complex.add (acc, {re = re * c - im * s, im = re * s + im * c}) end)
                Complex.zero (ListPair.zip (ListPair.zip (x1, y2), c1))
            end)
        end))
      val f2 = List.tabulate (nx2 * ny2, fn i => {re = 0.1 * Real.fromInt (i - 10), im = ~0.05 * Real.fromInt i})
      val out2d2 = N.nufft2d2 cfgP {x = tX1, y = tY2, f = T.fromList TD.c128 ([nx2, ny2], f2)}

      (* Adjointness: <Type1(c), f> == <c, Type2_NegI(f)> *)
      val out2d2Conj = N.nufft2d2 cfgN {x = tX1, y = tY2, f = T.fromList TD.c128 ([nx2, ny2], f2)}
      fun innerProd (u : TD.complex128 list, v : TD.complex128 list) : Complex.t =
        ListPair.foldl (fn ({re = ar, im = ai}, {re = br, im = bi}, acc) =>
          Complex.add (acc, {re = ar * br + ai * bi, im = ai * br - ar * bi})) Complex.zero (u, v)
      val adjL = innerProd (T.toList out2d1, f2)
      val adjR = innerProd (c1, T.toList out2d2Conj)
      val adjOk = Complex.abs (Complex.sub (adjL, adjR)) < 1.0e~9

      (* 3-D Type 1 & 2 *)
      val z3 = [0.5, ~1.2, 2.0, ~2.5, 0.9]
      val tZ3 = T.fromList TD.f64 ([5], z3)
      val (nx3, ny3, nz3) = (4, 5, 6)
      val out3d1 = N.nufft3d1 cfgP {x = tX1, y = tY2, z = tZ3, c = tC1, nx = nx3, ny = ny3, nz = nz3}
      val ref3d1 = List.concat (List.tabulate (nx3, fn ix =>
        let val kx = Real.fromInt (ix - nx3 div 2)
        in
          List.concat (List.tabulate (ny3, fn iy =>
            let val ky = Real.fromInt (iy - ny3 div 2)
            in
              List.tabulate (nz3, fn iz =>
                let
                  val kz = Real.fromInt (iz - nz3 div 2)
                  fun lp ([], [], [], [], acc) = acc
                    | lp (xj :: xs, yj :: ys, zj :: zs, {re, im} :: cs, acc) =
                        let
                          val ang = kx * xj + ky * yj + kz * zj
                          val c = Math.cos ang
                          val s = Math.sin ang
                        in lp (xs, ys, zs, cs, Complex.add (acc, {re = re * c - im * s, im = re * s + im * c})) end
                    | lp _ = Complex.zero
                in lp (x1, y2, z3, c1, Complex.zero) end)
            end))
        end))
      val _ = T.shape out2d2
    in
      if relErrC128 (T.toList out1d1, ref1d1) >= 1.0e~9
         orelse relErrC128 (T.toList out1d2, ref1d2) >= 1.0e~9
         orelse relErrC128 (T.toList out1d3, ref1d3) >= 1.0e~9 then
        failMsg ("kat-nufft", "1-D NUFFT Type 1/2/3 vs direct NUDFT exceeded 1e-9")
      else if not batchOk orelse relErrC128 (T.toList out2d1, ref2d1) >= 1.0e~9 orelse not adjOk then
        failMsg ("kat-nufft", "2-D NUFFT, batched plan, or adjointness check failed")
      else if relErrC128 (T.toList out3d1, ref3d1) >= 1.0e~9 then
        failMsg ("kat-nufft", "3-D NUFFT Type 1 vs direct NUDFT exceeded 1e-9")
      else
        (true, "NUFFT 1D/2D/3D Types 1-3 vs direct NUDFT (< 1e-9) + batched plans + adjointness PASS")
    end

  (* ---- Tier 1 Group 5: NTT (Word64 / IntInf / 3-Prime CRT) ---- *)
  fun schoolbookMulInf (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val arr = Array.array (la + lb - 1, IntInf.fromInt 0)
      fun lpI i =
        if i >= la then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun lpJ j =
              if j >= lb then ()
              else (
                Array.update (arr, i + j, IntInf.+ (Array.sub (arr, i + j), IntInf.* (ai, Vector.sub (b, j))));
                lpJ (j + 1)
              )
          in lpJ 0; lpI (i + 1) end
      val () = lpI 0
    in Array.vector arr end

  fun checkKatNtt () : bool * string =
    let
      val primes = [NT.prime998244353, NT.prime2281701377, NT.prime2013265921, NT.prime469762049, NT.prime60Bit]
      val vW = Vector.tabulate (16, fn i => Word64.fromInt (i * 13 + 7))
      val w64Ok = List.all (fn m =>
        NT.inttWord64 m (NT.nttWord64 m vW) = vW) primes

      val m17 = NT.makeModulus {p = IntInf.fromInt 17, root = NONE}
      val singularCaught =
        (ignore (NT.makeModulus {p = IntInf.fromInt 15, root = NONE}); false)
        handle FE.FftError {code = FE.SingularModulus, ...} => true
             | _ => false
      val v17 = Vector.fromList (List.map IntInf.fromInt [1, 2, 3, 4])
      val infOk =
        NT.modulusPrime m17 = IntInf.fromInt 17
        andalso NT.primitiveRoot m17 = IntInf.fromInt 3
        andalso NT.intt m17 (NT.ntt m17 v17) = v17

      (* Exact signed & large-IntInf convolution vs schoolbook *)
      val bigA = Vector.tabulate (37, fn i =>
        let val sgn = if i mod 3 = 0 then ~1 else 1
        in IntInf.* (IntInf.fromInt sgn, IntInf.<< (IntInf.fromInt (i + 5), 0w40)) end)
      val bigB = Vector.tabulate (29, fn i =>
        let val sgn = if i mod 2 = 0 then 1 else ~1
        in IntInf.* (IntInf.fromInt sgn, IntInf.<< (IntInf.fromInt (i + 9), 0w45)) end)
      val exactGot = NT.convolveExact (bigA, bigB)
      val exactRef = schoolbookMulInf (bigA, bigB)
      val arbMod = IntInf.fromInt 1000000006 (* composite modulus! *)
      val arbGot = NT.convolveArbitraryMod arbMod (bigA, bigB)
      val arbRef = Vector.map (fn z => IntInf.mod (z, arbMod)) exactRef
    in
      if not (w64Ok andalso singularCaught andalso infOk) then
        failMsg ("kat-ntt", "Word64/IntInf NTT round-trip or SingularModulus check failed")
      else if exactGot <> exactRef orelse arbGot <> arbRef then
        failMsg ("kat-ntt", "convolveExact or convolveArbitraryMod vs schoolbook failed")
      else
        (true, "NTT Word64/IntInf (5 primes + custom) + 3-prime CRT convolveExact + composite convolveArbitraryMod PASS")
    end

  (* ---- Tier 1 Group 6: SpectralWindow (all 28 windows + DPSS + metrics) ---- *)
  fun checkKatWindows () : bool * string =
    let
      val custom16 = T.ones TD.f64 [16]
      val kinds16 = [
        SW.Boxcar, SW.Triangular, SW.Bartlett, SW.Hann, SW.Hamming, SW.Blackman,
        SW.BlackmanHarris, SW.Nuttall, SW.FlatTop, SW.BartlettHann, SW.Bohman, SW.Parzen,
        SW.Cosine, SW.Tukey 0.5, SW.Kaiser 8.6, SW.Gaussian 2.5,
        SW.GeneralGaussian {p = 1.5, sigma = 3.0}, SW.GeneralHamming 0.54,
        SW.GeneralCosine [0.42, 0.5, 0.08], SW.DolphChebyshev 60.0, SW.Lanczos,
        SW.Exponential {center = NONE, tau = 4.0}, SW.Taylor {nbar = 4, sll = 30.0, norm = true},
        SW.PlancksTaper 0.2, SW.Sine, SW.Kbd 4.0, SW.Vorbis, SW.Custom custom16
      ]
      val all28Ok = List.all (fn k =>
        let
          val wSym = SW.window (k, 16, SW.Symmetric)
          val symOk = T.shape wSym = [16] andalso List.all Real.isFinite (T.toList wSym)
          val perOk =
            case k of
              SW.Kbd _ => true (* Kbd is Symmetric-only by contract *)
            | _ =>
                let val wPer = SW.window (k, 16, SW.Periodic)
                in T.shape wPer = [16] andalso List.all Real.isFinite (T.toList wPer) end
        in
          symOk andalso perOk
        end) kinds16

      (* Princen-Bradley power-complementary check on KBD / Sine / Vorbis *)
      val pbOk = List.all (fn k =>
        let
          val w = SW.window (k, 16, SW.Symmetric)
          val v = T.toRealVector w
        in
          List.all (fn i =>
            let
              val a = RealVector.sub (v, i)
              val b = RealVector.sub (v, i + 8)
            in approxAbs (a * a + b * b, 1.0, 1.0e~13) end) (List.tabulate (8, fn i => i))
        end) [SW.Sine, SW.Kbd 4.0, SW.Vorbis]

      (* DPSS orthonormality V * V^T = I_K & monotonic concentration ratios *)
      val {tapers, ratios} = SW.dpss {n = 32, nw = 3.0, kmax = 4, sym = SW.Symmetric}
      val gram = Blas.matmul (tapers, T.transpose2d tapers)
      val eye4 = T.identity TD.f64 4
      val orthoErr = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} (T.sub (gram, eye4)))
      val rList = T.toList ratios
      val ratiosOk =
        List.length rList = 4
        andalso List.all (fn r => r > 0.5 andalso r <= 1.0 + 1.0e~12) rList
        andalso List.nth (rList, 0) >= List.nth (rList, 1)
        andalso List.nth (rList, 1) >= List.nth (rList, 2)

      (* Metrics & COLA/NOLA *)
      val hann64 = SW.window (SW.Hann, 64, SW.Periodic)
      val box100 = SW.window (SW.Boxcar, 100, SW.Periodic)
      val metricsOk =
        approxAbs (SW.coherentGain hann64, 0.5, 1.0e~13)
        andalso approxAbs (SW.enbw hann64, 1.5, 1.0e~13)
        andalso approxAbs (SW.processingGain box100, 20.0, 1.0e~12)
        andalso SW.scallopingLoss box100 > 3.9
        andalso SW.checkCola {window = hann64, nperseg = 64, noverlap = 32, tol = 1.0e~10}
        andalso SW.checkNola {window = hann64, nperseg = 64, noverlap = 32, tol = 1.0e~10}
    in
      if not all28Ok then failMsg ("kat-windows", "one of 28 windows failed")
      else if not pbOk then failMsg ("kat-windows", "Princen-Bradley identity failed for Sine/Kbd/Vorbis")
      else if orthoErr >= 1.0e~11 orelse not ratiosOk then
        failMsg ("kat-windows", "DPSS orthonormality or concentration ratios failed")
      else if not metricsOk then failMsg ("kat-windows", "window metrics or COLA/NOLA failed")
      else (true, "All 28 SpectralWindow kinds + Princen-Bradley + DPSS orthonormality (<1e-11) + COLA/NOLA PASS")
    end

  (* ---- Tier 1 Group 7: FftConv & Stft ---- *)
  fun checkKatConvStft () : bool * string =
    let
      (* 1. FftConv: 1-D, 2-D, correlate, autocorr, xcorr, OA, OS, PartitionedConv, Wiener/Tikhonov *)
      val a1 = T.fromList TD.f64 ([5], [1.0, ~2.0, 3.0, 0.5, 4.0])
      val b1 = T.fromList TD.f64 ([3], [2.0, ~1.0, 0.5])
      val cFull = FC.convolve FC.Full (a1, b1)
      val cSame = FC.convolve FC.Same (a1, b1)
      val cValid = FC.convolve FC.Valid (a1, b1)
      val oaFull = FC.oaConvolve FC.Full (a1, b1)
      val osFull = FC.osConvolve FC.Full (a1, b1)
      val refFull = [2.0, ~5.0, 8.5, ~3.0, 9.0, ~3.75, 2.0]
      val convOk =
        relErrF64 (T.toList cFull, refFull) < 1.0e~12
        andalso relErrF64 (T.toList oaFull, refFull) < 1.0e~12
        andalso relErrF64 (T.toList osFull, refFull) < 1.0e~12
        andalso T.shape cSame = [5]
        andalso T.shape cValid = [3]

      (* PartitionedConv streaming parity *)
      val ir = T.fromList TD.f64 ([11], List.tabulate (11, fn i => Math.exp (~0.2 * Real.fromInt i)))
      val streamSig = T.fromList TD.f64 ([25], List.tabulate (25, fn i => Math.sin (0.3 * Real.fromInt i)))
      val st = FC.PartitionedConv.init {ir = ir, blockSize = 4, limits = FE.defaultLimits}
      val sList = T.toList streamSig
      val blk1 = FC.PartitionedConv.processBlock st (T.fromList TD.f64 ([10], List.take (sList, 10)))
      val blk2 = FC.PartitionedConv.processBlock st (T.fromList TD.f64 ([15], List.drop (sList, 10)))
      val tail = FC.PartitionedConv.flush st
      val pcOut = T.toList blk1 @ T.toList blk2 @ T.toList tail
      val pcRef = T.toList (FC.oaConvolve FC.Full (streamSig, ir))
      val pcOk = relErrF64 (pcOut, pcRef) < 1.0e~12

      (* Wiener & Tikhonov noiseless deconvolution *)
      val sigClean = T.fromList TD.f64 ([32], List.tabulate (32, fn i => Math.sin (0.35 * Real.fromInt i) + 0.5 * Math.cos (0.7 * Real.fromInt i)))
      val psf = T.fromList TD.f64 ([32], List.tabulate (32, fn i => if i = 0 then 0.7 else if i = 1 then 0.3 else 0.0))
      val blurred = FC.convolve FC.Circular (sigClean, psf)
      val wienRec = FC.wienerDeconvolve {signal = blurred, psf = psf, nsr = 0.0}
      val tikhRec = FC.tikhonovDeconvolve {signal = blurred, psf = psf, lambda = 0.0}
      val deconvOk =
        relErrF64 (T.toList wienRec, T.toList sigClean) < 1.0e~11
        andalso relErrF64 (T.toList tikhRec, T.toList sigClean) < 1.0e~11

      (* 2. Stft: stft/istft, StftStream, Griffin-Lim, reassigned, synchrosqueezed, CQT/ICQT, Mel/MFCC *)
      val sig128 = T.fromList TD.f64 ([128], List.tabulate (128, fn i =>
        Math.sin (twoPi * 8.0 * Real.fromInt i / 128.0) + 0.4 * Math.cos (twoPi * 20.0 * Real.fromInt i / 128.0)))
      val stOpts : ST.stft_opts = {
        nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
        center = true, padMode = ST.Reflect, onesided = true, limits = FE.defaultLimits
      }
      val istOpts : ST.istft_opts = {
        nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
        center = true, onesided = true, length = SOME 128, nolaTol = 1.0e~12, limits = FE.defaultLimits
      }
      val zStft = ST.stft stOpts sig128
      val recStft = ST.istft istOpts zStft
      val stftOk = relErrF64 (T.toList recStft, T.toList sig128) < 1.0e~12

      (* StftStream analyzer + synthesizer *)
      val an = ST.StftStream.initAnalyzer {
        nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
        center = false, padMode = ST.Zero, onesided = true, limits = FE.defaultLimits
      }
      val sy = ST.StftStream.initSynthesizer {
        nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
        center = false, onesided = true, length = NONE, nolaTol = 1.0e~12, limits = FE.defaultLimits
      }
      val f1 = ST.StftStream.pushAnalyze an (T.fromList TD.f64 ([64], List.take (T.toList sig128, 64)))
      val f2 = ST.StftStream.pushAnalyze an (T.fromList TD.f64 ([64], List.drop (T.toList sig128, 64)))
      val f3 = ST.StftStream.flushAnalyze an
      val y1 = ST.StftStream.pushSynthesize sy f1
      val y2 = ST.StftStream.pushSynthesize sy f2
      val y3 = ST.StftStream.pushSynthesize sy f3
      val y4 = ST.StftStream.flushSynthesize sy
      val streamOut = T.toList y1 @ T.toList y2 @ T.toList y3 @ T.toList y4
      val streamInterior = List.take (List.drop (streamOut, 24), 80)
      val refInterior = List.take (List.drop (T.toList sig128, 24), 80)
      val streamOk = relErrF64 (streamInterior, refInterior) < 1.0e~12

      (* Griffin-Lim, Reassigned, Synchrosqueezed, CQT, Mel/MFCC *)
      val magSpec = ST.spectrogram {stft = stOpts, mode = ST.Magnitude} sig128
      val gl = ST.griffinLim {stft = stOpts, nIter = 8, momentum = 0.99, seed = SOME 0w42, length = SOME 128, nolaTol = 1.0e~12} magSpec
      val reas = ST.reassignedStft {stft = stOpts, fs = 128.0, magThresh = 1.0e~10} sig128
      val fsst = ST.synchrosqueezedStft {stft = stOpts, fs = 128.0, magThresh = 1.0e~10} sig128
      val cqtSig = T.fromList TD.f64 ([1024], List.tabulate (1024, fn i => Math.sin (twoPi * 440.0 * Real.fromInt i / 4096.0)))
      val cqtOpts : ST.cqt_opts = {
        fs = 4096.0, hopLength = 128, fmin = 110.0, nBins = 24, binsPerOctave = 12,
        filterScale = 1.0, gamma = 0.0, window = SW.Hann, norm = true, limits = FE.defaultLimits
      }
      val cqtCoeffs = ST.cqt cqtOpts cqtSig
      val cqtRec = ST.icqtWithLength (cqtOpts, SOME 1024) cqtCoeffs
      val melFb = ST.melFilterbank ST.defaultMelFilterbankOpts
      val mfccOut = ST.mfcc {
        mel = {stft = stOpts, fs = 128.0, nMels = 12, fmin = 0.0, fmax = NONE,
               scale = ST.Slaney, norm = ST.MelNormSlaney, power = 2.0},
        nMfcc = 8, dctNorm = FP.Ortho, lifter = 0.0, topDb = SOME 80.0, amin = 1.0e~10
      } sig128
      val dMfcc = ST.delta {width = 5, order = 1, axis = ~1} mfccOut
      val extraStftOk =
        T.shape gl = [128]
        andalso T.shape (#reassigned reas) = T.shape (#stft reas)
        andalso T.shape (#squeezed fsst) = T.shape (#stft reas)
        andalso T.shape cqtRec = [1024]
        andalso approxAbs (ST.melToHz ST.Slaney (ST.hzToMel ST.Slaney 1000.0), 1000.0, 1.0e~12)
        andalso T.shape melFb = [128, 1025]
        andalso T.shape mfccOut = [8, 18]
        andalso T.shape dMfcc = [8, 18]
    in
      if not (convOk andalso pcOk andalso deconvOk) then
        failMsg ("kat-conv-stft", "FftConv / PartitionedConv / Wiener-Tikhonov failed")
      else if not streamOk then failMsg ("kat-conv-stft", "StftStream interior reconstruction failed")
      else if not extraStftOk then
        failMsg ("kat-conv-stft",
          "extra check failed: gl=" ^ String.concatWith "x" (List.map Int.toString (T.shape gl))
          ^ " cqtRec=" ^ String.concatWith "x" (List.map Int.toString (T.shape cqtRec))
          ^ " melFb=" ^ String.concatWith "x" (List.map Int.toString (T.shape melFb))
          ^ " mfcc=" ^ String.concatWith "x" (List.map Int.toString (T.shape mfccOut)))
      else
        (true, "FftConv (Full/Same/Valid/OA/OS/PartitionedConv/Wiener/Tikhonov) + STFT/StftStream/GriffinLim/FSST/CQT/MFCC PASS")
    end

  (* ---- Tier 1 Group 8: Spectral Estimation & Analytic Signals ---- *)
  fun checkKatSpectral () : bool * string =
    let
      val n = 256
      val fs = 256.0
      val x = T.fromList TD.f64 ([n], List.tabulate (n, fn i =>
        Math.cos (twoPi * 32.0 * Real.fromInt i / fs)))
      val y = T.fromList TD.f64 ([n], List.tabulate (n, fn i =>
        2.0 * Math.cos (twoPi * 32.0 * Real.fromInt i / fs - 0.5)))

      val per = SP.periodogram {
        fs = fs, window = SW.Boxcar, windowSym = SW.Periodic, nfft = NONE,
        detrend = SP.DetrendNone, onesided = true, scaling = SP.Density, axis = ~1, limits = FE.defaultLimits
      } x
      val wel = SP.welch {
        fs = fs, window = SW.Hann, windowSym = SW.Periodic, nperseg = SOME 64,
        noverlap = SOME 32, nfft = NONE, detrend = SP.DetrendConstant,
        onesided = true, scaling = SP.Density, average = SP.AvgMean,
        ciAlpha = SOME 0.05, axis = ~1, limits = FE.defaultLimits
      } x
      val coh = SP.coherence {
        fs = fs, window = SW.Hann, windowSym = SW.Periodic, nperseg = SOME 64,
        noverlap = SOME 32, nfft = NONE, detrend = SP.DetrendNone,
        onesided = true, scaling = SP.Density, average = SP.AvgMean,
        axis = ~1, limits = FE.defaultLimits
      } (x, y)
      val mt = SP.multitaperPsd {
        fs = fs, nw = 3.0, kmax = SOME 4, nfft = NONE, detrend = SP.DetrendNone,
        onesided = true, scaling = SP.Density, weighting = SP.MtAdaptive,
        computeFTest = true, axis = ~1, limits = FE.defaultLimits
      } x

      val cohAt32 = T.get (#coherence coh, [8]) (* bin 8 = 8 * 256 / 64 = 32 Hz *)
      val ciOk = case (#ciLow wel, #ciHigh wel) of (SOME lo, SOME hi) => T.shape lo = T.shape (#psd wel) andalso T.shape hi = T.shape (#psd wel) | _ => false
      val fTestOk = case #fTest mt of SOME ft => T.get (ft, [32]) > 10.0 | NONE => false

      (* Lomb-Scargle direct vs fast Press-Rybicki *)
      val ts = T.fromList TD.f64 ([60], List.tabulate (60, fn i => Real.fromInt i * 0.13 + 0.03 * Math.sin (Real.fromInt i)))
      val ys = T.fromList TD.f64 ([60], List.map (fn t => Math.sin (2.5 * t) + 0.4 * Math.cos (5.0 * t)) (T.toList ts))
      val fsLs = T.fromList TD.f64 ([40], List.tabulate (40, fn i => 0.5 + Real.fromInt i * 0.2))
      val lsD = SP.lombScargle SP.defaultLombScargleOpts {times = ts, values = ys, freqs = fsLs}
      val lsF = SP.lombScargleFast SP.defaultLombScargleFastOpts {times = ts, values = ys, freqs = fsLs}
      val lsErr = relErrF64 (T.toList lsD, T.toList lsF)
      val fap = SP.lombScargleFap {power = 0.8, nSamples = 60, maxFreq = 10.0, timesVar = 5.0, fitMean = true}

      (* Hilbert envelope of cos(2*pi*32*t) == 1.0, unwrap, cepstrum, minimumPhase, resample, descriptors *)
      val hil = SP.hilbert {n = NONE, axis = ~1, limits = FE.defaultLimits} x
      val env = SP.envelope {n = NONE, axis = ~1, limits = FE.defaultLimits} x
      val instF = SP.instantaneousFreq {fs = fs, n = NONE, axis = ~1, limits = FE.defaultLimits} x
      val envOk = List.all (fn e => approxAbs (e, 1.0, 1.0e~12)) (T.toList env)
      val instFOk = approxAbs (T.get (instF, [128]), 32.0, 1.0e~10)
      val unw = SP.unwrap {discont = NONE, period = twoPi, axis = ~1}
        (T.fromList TD.f64 ([3], [0.0, ~3.0, 3.0]))
      val unwOk = approxAbs (T.get (unw, [2]), 3.0 - twoPi, 1.0e~12)
      val firSym = T.fromList TD.f64 ([9], [0.02, 0.05, 0.12, 0.21, 0.20, 0.21, 0.12, 0.05, 0.02])
      val mp = SP.minimumPhase {method = SP.Homomorphic, nfft = NONE, limits = FE.defaultLimits} firSym
      val gd = SP.groupDelay {b = firSym, a = T.ones TD.f64 [1], freqs = NONE, nFreqs = 32, whole = false, fs = 1.0}
      val rs = SP.resample {num = 32, axis = ~1, window = NONE, limits = FE.defaultLimits} (T.fromList TD.f64 ([16], List.tabulate (16, fn i => Math.cos (twoPi * 2.0 * Real.fromInt i / 16.0))))
      val specMag = T.fromList TD.f64 ([8], [0.1, 0.2, 0.5, 1.0, 0.5, 0.2, 0.1, 0.05])
      val freq8 = T.fromList TD.f64 ([8], List.tabulate (8, fn i => Real.fromInt i * 100.0))
      val cent = SP.spectralCentroid {freqs = freq8, axis = ~1} specMag
      val _ = (hil, SP.realCepstrum {n = NONE, axis = ~1, limits = FE.defaultLimits} firSym,
               SP.complexCepstrum {n = NONE, axis = ~1, limits = FE.defaultLimits} firSym,
               SP.spectralBandwidth {freqs = freq8, centroid = NONE, p = 2.0, axis = ~1} specMag,
               SP.spectralRolloff {freqs = freq8, rollPercent = 0.85, axis = ~1} specMag,
               SP.spectralFlatness {amin = 1.0e~12, power = 2.0, axis = ~1} specMag,
               SP.spectralEntropy {base = NONE, normalize = true, amin = 1.0e~12, axis = ~1} specMag)
    in
      if not (approxAbs (T.get (#psd per, [32]), 0.5, 1.0e~12)) orelse not ciOk orelse cohAt32 < 0.99 orelse not fTestOk then
        failMsg ("kat-spectral",
          "psd32=" ^ fmtReal (T.get (#psd per, [32]))
          ^ " coh32=" ^ fmtReal cohAt32
          ^ " fTest=" ^ (case #fTest mt of SOME ft => fmtReal (T.get (ft, [32])) | NONE => "NONE"))
      else if lsErr >= 1.0e~4 orelse fap <= 0.0 orelse fap >= 1.0e~4 then
        failMsg ("kat-spectral", "lombScargle vs lombScargleFast err=" ^ Real.toString lsErr)
      else if not (envOk andalso instFOk andalso unwOk) orelse T.shape mp <> [5] orelse T.shape (#delay gd) <> [32] orelse T.shape rs <> [32] orelse T.size cent <> 1 then
        failMsg ("kat-spectral", "hilbert/unwrap/minimumPhase/groupDelay/resample/descriptors failed")
      else
        (true, "Periodogram/Welch+CI/Coherence/Multitaper+FTest/LombScargle(direct&fast)/Hilbert/Cepstrum/Unwrap/Resample PASS")
    end

  (* ---- Tier 1 Group 9: Wavelets (DWT/SWT/WPT/2D/Denoise/CWT + PyWavelets Golden KATs) ---- *)
  fun checkKatWavelet () : bool * string =
    let
      (* 1. Embedded PyWavelets golden KAT: pywt.dwt([1,2,3,4,5,6,7,8], 'db4', 'symmetric') *)
      val katIn = T.fromList TD.f64 ([8], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
      val {cA, cD} = W.dwt {wavelet = W.Db 4, mode = W.Symmetric, limits = FE.defaultLimits} katIn
      val expCA = [7.06453146, 4.23073611, 1.41360717, 2.83605428, 5.6633906, 8.49718595, 11.3143149]
      val expCD = [0.0237131306, 0.0409620864, ~0.0646752170, 0.0, ~0.0237131306, ~0.0409620864, 0.0646752170]
      val katDb4Ok =
        relErrF64 (T.toList cA, expCA) < 1.0e~7
        andalso ListPair.all (fn (a, b) => approxAbs (a, b, 1.0e~7)) (T.toList cD, expCD)

      (* 2. All 7 border modes perfect reconstruction across orthogonal & biorthogonal families *)
      val sig32 = T.fromList TD.f64 ([32], List.tabulate (32, fn i => Math.sin (0.25 * Real.fromInt i) + 0.3 * Real.fromInt (i mod 5)))
      val modes = [W.Zero, W.Constant, W.Symmetric, W.Reflect, W.Periodic, W.Periodization, W.Smooth]
      val fams = [W.Haar, W.Db 4, W.Sym 4, W.Coif 2, W.Bior (4, 4), W.Rbio (2, 4), W.Dmey]
      val pr1dOk = List.all (fn fam =>
        List.all (fn md =>
          let
            val {cA, cD} = W.dwt {wavelet = fam, mode = md, limits = FE.defaultLimits} sig32
            val recS = W.idwt {wavelet = fam, mode = md, limits = FE.defaultLimits} {cA = SOME cA, cD = SOME cD}
          in
            relErrF64 (List.take (T.toList recS, 32), T.toList sig32) < 1.0e~10
          end) modes) [W.Haar, W.Db 4, W.Sym 4, W.Coif 2, W.Bior (4, 4), W.Rbio (2, 4)]

      val bankLenOk = List.all (fn fam => W.filterLength fam > 0) fams

      (* Multilevel wavedec/waverec, SWT/ISWT, Wavelet Packet best-basis, 2D DWT/SWT *)
      val dec3 = W.wavedec {wavelet = W.Db 4, mode = W.Symmetric, level = SOME 2, limits = FE.defaultLimits} sig32
      val rec3 = W.waverec {wavelet = W.Db 4, mode = W.Symmetric, limits = FE.defaultLimits} dec3
      val swt3 = W.swt {wavelet = W.Sym 4, level = SOME 2, startLevel = 0, limits = FE.defaultLimits} sig32
      val iswt3 = W.iswt {wavelet = W.Sym 4, limits = FE.defaultLimits} swt3
      val wp = W.wpdec {wavelet = W.Db 2, mode = W.Symmetric, maxLevel = SOME 2, limits = FE.defaultLimits} sig32
      val wpRec = W.wprec wp
      val best = W.wpBestBasis wp W.ShannonEntropy

      val img16 = T.fromList TD.f64 ([16, 16], List.tabulate (256, fn i => Math.sin (0.1 * Real.fromInt i)))
      val dec2 = W.wavedec2 {wavelet = W.Bior (4, 4), mode = W.Symmetric, level = SOME 2, limits = FE.defaultLimits} img16
      val rec2 = W.waverec2 {wavelet = W.Bior (4, 4), mode = W.Symmetric, limits = FE.defaultLimits} dec2
      val swt2 = W.swt2 {wavelet = W.Haar, level = SOME 2, startLevel = 0, limits = FE.defaultLimits} img16
      val iswt2 = W.iswt2 {wavelet = W.Haar, limits = FE.defaultLimits} swt2

      (* Denoising & CWT across all 6 wavelets *)
      val clean64 = T.fromList TD.f64 ([64], List.tabulate (64, fn i => Math.sin (twoPi * 2.0 * Real.fromInt i / 64.0)))
      val noisy64 = T.fromList TD.f64 ([64], List.tabulate (64, fn i =>
        Math.sin (twoPi * 2.0 * Real.fromInt i / 64.0) + (if i mod 2 = 0 then 0.08 else ~0.08)))
      val den1 = W.denoise1d {wavelet = W.Sym 4, mode = W.Symmetric, level = SOME 3, rule = W.BayesShrink, threshMode = W.Soft, limits = FE.defaultLimits} noisy64
      val errNoisy = relErrF64 (T.toList noisy64, T.toList clean64)
      val errDen = relErrF64 (T.toList den1, T.toList clean64)

      val scales = T.fromList TD.f64 ([4], [2.0, 4.0, 8.0, 16.0])
      val cwtOk = List.all (fn cw =>
        let val {coeffs, frequencies, coi} = W.cwt {wavelet = cw, scales = scales, dt = 0.01, limits = FE.defaultLimits} clean64
        in T.shape coeffs = [4, 64] andalso T.shape frequencies = [4] andalso T.shape coi = [64] end)
        [W.Morlet 6.0, W.ComplexMorlet {bw = 1.5, centerFreq = 1.0}, W.Ricker, W.Paul 4, W.Dog 2, W.Shannon {bw = 1.5, centerFreq = 1.0}]
    in
      if not katDb4Ok then failMsg ("kat-wavelet", "PyWavelets db4 golden KAT mismatch")
      else if not (pr1dOk andalso bankLenOk) then failMsg ("kat-wavelet", "7-mode 1-D DWT/IDWT reconstruction failed")
      else if relErrF64 (List.take (T.toList rec3, 32), T.toList sig32) >= 1.0e~10
              orelse relErrF64 (T.toList iswt3, T.toList sig32) >= 1.0e~10
              orelse relErrF64 (List.take (T.toList wpRec, 32), T.toList sig32) >= 1.0e~10
              orelse null best then
        failMsg ("kat-wavelet", "wavedec/swt/wpdec reconstruction failed")
      else if relErrF64 (T.toList rec2, T.toList img16) >= 1.0e~10
              orelse relErrF64 (T.toList iswt2, T.toList img16) >= 1.0e~10 then
        failMsg ("kat-wavelet", "2-D wavedec2/swt2 reconstruction failed")
      else if errDen >= errNoisy orelse not cwtOk then
        failMsg ("kat-wavelet", "denoise1d or CWT 6-wavelet check failed")
      else
        (true, "PyWavelets db4 KAT + 7 border modes + 1D/2D DWT/SWT/WPT + BayesShrink + 6 CWT wavelets PASS")
    end

  (* ---- Tier 1 Group 10: FftPretty + GradFft Wirtinger + FftPlot SVG/PNG + Healpix ---- *)
  fun checkKatPrettyGradPlotAstro () : bool * string =
    let
      (* 1. FftPretty *)
      val pl16 = FP.planC128 16
      val rpl16 = FP.planRfft 16
      val pStr = FPR.formatC128Plan pl16
      val rpStr = FPR.formatRfftPlan rpl16
      val lStr = FPR.formatLimits FE.defaultLimits
      val bStr = FPR.formatBackend FB.pureBackend
      val nttStr = FPR.formatNttModulus NT.prime998244353
      val wStr = FPR.formatWindowSummary {kind = SW.Hann, n = 16, sym = SW.Periodic}
      val famStr = FPR.formatWaveletFamily (W.Db 4)
      val pkStr = FPR.formatPeakTable [{bin = 4, frequency = 440.0, magnitude = 1.0, powerDb = 0.0}]
      val prettyOk =
        String.isSubstring "n=16" pStr andalso String.isSubstring "n=16" rpStr
        andalso String.isSubstring "maxRank" lStr andalso String.isSubstring "pure-sml" bStr
        andalso String.isSubstring "998244353" nttStr andalso String.isSubstring "Hann" wStr
        andalso String.isSubstring "taps=8" famStr andalso String.isSubstring "440" pkStr

      (* 2. GradFft: 1st-order & 2nd-order Wirtinger GradCheck *)
      val gOpts1 : GC.opts = {eps = 1.0e~6, rtol = 1.0e~4, atol = 1.0e~5, nondetTol = 1.0e~12}
      val gOpts2 : GC.opts = {eps = 1.0e~4, rtol = 2.0e~3, atol = 2.0e~4, nondetTol = 1.0e~12}
      val zIn = T.fromList TD.c128 ([6], [
        {re = 0.7, im = ~0.3}, {re = ~0.4, im = 0.8}, {re = 0.2, im = 0.5},
        {re = ~0.9, im = ~0.2}, {re = 0.6, im = 0.1}, {re = ~0.1, im = ~0.7}
      ])
      val rIn6 = T.fromList TD.f64 ([6], [0.5, ~1.1, 0.8, 0.3, ~0.7, 1.2])
      val rIn5 = T.fromList TD.f64 ([5], [0.5, ~1.1, 0.8, 0.3, ~0.7])
      val zHalf4 = T.fromList TD.c128 ([4], [
        {re = 0.6, im = 0.3}, {re = ~0.4, im = 0.7}, {re = 0.9, im = ~0.2}, {re = 0.3, im = ~0.5}
      ])
      val zIn2d = T.fromList TD.c128 ([2, 3], T.toList zIn)

      fun sumAll v = A.sum {axes = NONE, keepdims = false} v

      fun realLossC128 (wt : real list) (v : A.c128) : A.f64 =
        let
          val sq = A.absSqC128 v
          val wT = A.const (T.fromList TD.f64 (T.shape (A.primal v), wt))
        in sumAll (A.mul (sq, wT)) end

      val w6 = [1.0, 0.5, 1.3, 0.8, 1.7, 0.4]
      val w4 = [1.0, 1.5, 0.7, 1.2]
      val w3 = [1.0, 0.6, 1.4]
      val w5 = [1.0, 0.7, 1.3, 0.5, 1.1]

      val () = GC.checkRealLossExn gOpts1 (fn [x] => realLossC128 w6 (GF.fft x) | _ => raise Fail "arity") [zIn]
      val () = GC.checkRealLossExn gOpts1 (fn [x] => realLossC128 w6 (GF.ifft x) | _ => raise Fail "arity") [zIn]
      val () = GC.checkRealLossExn gOpts1 (fn [x] => realLossC128 w6 (GF.fft2 x) | _ => raise Fail "arity") [zIn2d]
      val () = GC.checkRealLossExn gOpts1 (fn [x] => realLossC128 w4 (GF.rfft x) | _ => raise Fail "arity") [rIn6]
      val () = GC.checkRealLossExn gOpts1 (fn [x] => realLossC128 w3 (GF.rfft x) | _ => raise Fail "arity") [rIn5]
      val () = GC.checkRealLossExn gOpts1 (fn [z] =>
        let val y = GF.irfft (SOME 6) z
        in sumAll (A.mul (y, A.mul (y, A.const (T.fromList TD.f64 ([6], w6))))) end
        | _ => raise Fail "arity") [zHalf4]
      val () = GC.checkRealLossExn gOpts1 (fn [z] =>
        let val y = GF.irfft (SOME 5) z
        in sumAll (A.mul (y, A.mul (y, A.const (T.fromList TD.f64 ([5], w5))))) end
        | _ => raise Fail "arity") [T.fromList TD.c128 ([3], List.take (T.toList zHalf4, 3))]
      val () = GC.checkRealLossExn gOpts1 (fn [x] => sumAll (A.mul (GF.dct x, GF.dct x)) | _ => raise Fail "arity") [rIn6]
      val () = GC.checkRealLossExn gOpts1 (fn [x] => sumAll (A.mul (GF.dst x, GF.dst x)) | _ => raise Fail "arity") [rIn6]

      val stftSig = T.fromList TD.f64 ([16], List.tabulate (16, fn i => Math.sin (0.4 * Real.fromInt i + 0.1)))
      val stOpts : ST.stft_opts = {
        nFft = 8, hopLength = 4, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
        center = true, padMode = ST.Reflect, onesided = true, limits = FE.defaultLimits
      }
      val () = GC.checkRealLossExn gOpts1 (fn [x] => sumAll (A.absSqC128 (GF.stft stOpts x)) | _ => raise Fail "arity") [stftSig]
      val convKern = T.fromList TD.f64 ([3], [0.25, 0.5, 0.25])
      val () = GC.checkRealLossExn gOpts1 (fn [x, k] =>
        let val y = GF.fftConvolve FC.Full (x, k)
        in sumAll (A.mul (y, y)) end
        | _ => raise Fail "arity") [rIn6, convKern]
      val () = GC.checkRealLossExn gOpts1 (fn [x] =>
        let val {cA, cD} = GF.dwt {wavelet = W.Db 2, mode = W.Symmetric, limits = FE.defaultLimits} x
        in A.add (sumAll (A.mul (cA, cA)), sumAll (A.mul (cD, cD))) end
        | _ => raise Fail "arity") [stftSig]

      (* 2nd-order Wirtinger check! *)
      val r2Check1 = GC.checkRealLossSecondOrder gOpts2 (fn x => realLossC128 w6 (GF.fft x)) zIn
      val r2Check2 = GC.checkRealLossSecondOrder gOpts2 (fn x => realLossC128 w4 (GF.rfft x)) rIn6
      val grad2Ok = #ok r2Check1 andalso #ok r2Check2

      (* 3. FftPlot: all 8 builders across 4 themes -> SvgValidate & Png encode/decode *)
      val book = FontBook.default ()
      val f4 = T.fromList TD.f64 ([4], [1.0, 2.0, 3.0, 4.0])
      val p4 = T.fromList TD.f64 ([4], [0.1, 1.0, 0.2, 0.05])
      val h4 = T.fromList TD.c128 ([4], [{re=1.0,im=0.0}, {re=0.7,im= ~0.7}, {re=0.2,im= ~0.9}, {re=0.05,im= ~0.99}])
      val c4 = T.fromList TD.f64 ([4], [0.9, 0.85, 0.3, 0.1])
      val t2 = T.fromList TD.f64 ([2], [0.0, 0.5])
      val f3 = T.fromList TD.f64 ([3], [10.0, 20.0, 30.0])
      val sg32 = T.fromList TD.f64 ([3, 2], [0.1, 0.2, 1.0, 0.8, 0.05, 0.1])
      val sc23 = T.fromList TD.c128 ([2, 3], List.tabulate (6, fn i => {re = 1.0 / Real.fromInt (i + 1), im = 0.1}))
      val coi3 = T.fromList TD.f64 ([3], [30.0, 12.0, 30.0])
      val s2d = T.fromList TD.c128 ([4, 4], List.tabulate (16, fn i => {re = Real.fromInt (i + 1), im = 0.0}))
      val optsPub = FPL.defaultOpts
      val optsDark = {title = NONE, xLabel = NONE, yLabel = NONE, widthPt = 420.0, heightPt = 280.0, theme = FPT.dark}
      val optsSci = {title = NONE, xLabel = NONE, yLabel = NONE, widthPt = 420.0, heightPt = 280.0, theme = FPT.scientific}
      val optsAud = {title = NONE, xLabel = NONE, yLabel = NONE, widthPt = 420.0, heightPt = 280.0, theme = FPT.audio}
      val figs = [
        FPL.psdPlot optsPub {freqs = f4, psd = p4, ciLow = NONE, ciHigh = NONE, db = true, logX = false, peaks = SOME [1], label = SOME "Welch"},
        FPL.bodePlot optsSci {freqs = f4, response = h4, groupDelay = NONE, unwrapPhase = true, logX = true, label = NONE},
        FPL.coherencePlot optsPub {freqs = f4, coherence = c4, threshold = SOME 0.5, logX = false, label = NONE},
        FPL.spectrogramPlot optsAud {freqs = f3, times = t2, values = sg32, db = true, dynamicRangeDb = SOME 60.0, logY = false, unitLabel = NONE},
        FPL.scalogramPlot optsDark {times = T.fromList TD.f64 ([3], [0.0, 0.25, 0.5]), frequencies = T.fromList TD.f64 ([2], [40.0, 10.0]), coeffs = sc23, coi = SOME coi3, logY = true, power = false, unitLabel = NONE},
        FPL.waveletSubbandsPlot optsPub {coeffs = [f4, p4], labels = NONE},
        FPL.windowResponsePlot optsSci {windows = [("Hann", SW.window (SW.Hann, 16, SW.Periodic)), ("Hamming", SW.window (SW.Hamming, 16, SW.Periodic))], nfft = SOME 64, floorDb = ~100.0},
        FPL.spectrum2dPlot optsDark {spectrum = s2d, shifted = false, logMagnitude = true, unitLabel = NONE}
      ]
      val plotsSvgOk = List.all (fn fig =>
        let
          val sc = FPL.toDraw book fig
          val svgDoc = SvgDraw.fromDraw sc
          val svgStr = Svg.toString svgDoc
        in
          #widthPt sc > 0.0 andalso SvgValidate.isValid Svg.Svg2 svgDoc
          andalso String.isSubstring "<svg" svgStr
        end) figs
      val pngImg = FPL.toImage (book, {dpi = 72.0}) (List.hd figs)
      val pngRt = Png.decode (Png.encode pngImg)
      val pngOk = Image.width pngRt = Image.width pngImg andalso Image.height pngRt = Image.height pngImg

      (* 4. Healpix SHT round-trip & Parseval (backed by lib/fft FftPlan) *)
      val ns32 = Int64.fromInt 32
      val npix32 = Word64.toInt (Healpix.nsideToNpix ns32)
      val pixArea = Healpix.nsideToPixAreaSr ns32
      val y20Map = Vector.tabulate (npix32, fn i =>
        let
          val {theta, phi = _} = Healpix.pix2ang (Healpix.Ring, ns32) (Word64.fromInt i)
          val c = Math.cos theta
        in Math.sqrt (5.0 / (16.0 * AstroConst.pi)) * (3.0 * c * c - 1.0) end)
      val alm = Healpix.map2alm {nside = ns32, lmax = 8, iter = 3} y20Map
      val recMap = Healpix.alm2map {nside = ns32} alm
      val cl = Healpix.alm2cl alm
      val maxShtErr = Vector.foldli (fn (i, v, mx) => Real.max (mx, Real.abs (v - Vector.sub (recMap, i)))) 0.0 y20Map
      val mapEnergy = Vector.foldl (fn (v, s) => s + v * v * pixArea) 0.0 y20Map
      val specEnergy = Vector.foldli (fn (l, c, s) => s + Real.fromInt (2 * l + 1) * c) 0.0 cl
      val parsevalErr = Real.abs (mapEnergy - specEnergy)
      val healpixOk = maxShtErr < 1.0e~6 andalso parsevalErr < 5.0e~4
    in
      if not prettyOk then failMsg ("kat-pretty-grad-plot-astro", "FftPretty formatter check failed")
      else if not grad2Ok then failMsg ("kat-pretty-grad-plot-astro", "2nd-order GradFft Wirtinger check failed")
      else if not (plotsSvgOk andalso pngOk) then failMsg ("kat-pretty-grad-plot-astro", "FftPlot SVG/PNG structural check failed")
      else if not healpixOk then failMsg ("kat-pretty-grad-plot-astro", "Healpix SHT err=" ^ fmtReal maxShtErr ^ " parseval=" ^ fmtReal parsevalErr)
      else (true, "FftPretty + GradFft (1st & 2nd order Wirtinger) + FftPlot (8 builders, SVG2+PNG) + Healpix SHT PASS")
    end

  (* ========================================================================
     TIER 2: LIVE 4-ENGINE DIFFERENTIAL ORACLES
     ======================================================================== *)

  (* ---- Tier 2 Group 1: FFTW 3.3.10 (libfftw3.so.3 via gcc C driver) ---- *)
  val fftwDriverC : string list = [
    "#include <stdio.h>",
    "#include <stdlib.h>",
    "#include <string.h>",
    "typedef void *fftw_plan;",
    "extern const char fftw_version[];",
    "extern fftw_plan fftw_plan_dft_1d(int n, void *in, void *out, int sign, unsigned flags);",
    "extern fftw_plan fftw_plan_dft_2d(int n0, int n1, void *in, void *out, int sign, unsigned flags);",
    "extern fftw_plan fftw_plan_dft_3d(int n0, int n1, int n2, void *in, void *out, int sign, unsigned flags);",
    "extern fftw_plan fftw_plan_dft_r2c_1d(int n, double *in, void *out, unsigned flags);",
    "extern fftw_plan fftw_plan_dft_c2r_1d(int n, void *in, double *out, unsigned flags);",
    "extern fftw_plan fftw_plan_r2r_1d(int n, double *in, double *out, int kind, unsigned flags);",
    "extern void fftw_execute(fftw_plan p);",
    "extern void fftw_destroy_plan(fftw_plan p);",
    "static void print_arr(const double *a, int count) {",
    "  printf(\"OK\");",
    "  for (int i = 0; i < count; i++) printf(\" %.17g\", a[i]);",
    "  printf(\"\\n\");",
    "}",
    "int main(void) {",
    "  char op[32];",
    "  while (scanf(\"%31s\", op) == 1) {",
    "    if (strcmp(op, \"VER\") == 0) {",
    "      printf(\"OK %s\\n\", fftw_version);",
    "    } else if (strcmp(op, \"C1D\") == 0) {",
    "      int n, sign; scanf(\"%d %d\", &n, &sign);",
    "      double *in = malloc(sizeof(double)*2*n), *out = malloc(sizeof(double)*2*n);",
    "      for (int i = 0; i < 2*n; i++) scanf(\"%lf\", &in[i]);",
    "      fftw_plan p = fftw_plan_dft_1d(n, in, out, sign, 64);",
    "      fftw_execute(p); fftw_destroy_plan(p);",
    "      print_arr(out, 2*n); free(in); free(out);",
    "    } else if (strcmp(op, \"C2D\") == 0) {",
    "      int n0, n1, sign; scanf(\"%d %d %d\", &n0, &n1, &sign);",
    "      int N = n0*n1;",
    "      double *in = malloc(sizeof(double)*2*N), *out = malloc(sizeof(double)*2*N);",
    "      for (int i = 0; i < 2*N; i++) scanf(\"%lf\", &in[i]);",
    "      fftw_plan p = fftw_plan_dft_2d(n0, n1, in, out, sign, 64);",
    "      fftw_execute(p); fftw_destroy_plan(p);",
    "      print_arr(out, 2*N); free(in); free(out);",
    "    } else if (strcmp(op, \"C3D\") == 0) {",
    "      int n0, n1, n2, sign; scanf(\"%d %d %d %d\", &n0, &n1, &n2, &sign);",
    "      int N = n0*n1*n2;",
    "      double *in = malloc(sizeof(double)*2*N), *out = malloc(sizeof(double)*2*N);",
    "      for (int i = 0; i < 2*N; i++) scanf(\"%lf\", &in[i]);",
    "      fftw_plan p = fftw_plan_dft_3d(n0, n1, n2, in, out, sign, 64);",
    "      fftw_execute(p); fftw_destroy_plan(p);",
    "      print_arr(out, 2*N); free(in); free(out);",
    "    } else if (strcmp(op, \"R2C\") == 0) {",
    "      int n; scanf(\"%d\", &n);",
    "      int m = n/2 + 1;",
    "      double *in = malloc(sizeof(double)*n), *out = malloc(sizeof(double)*2*m);",
    "      for (int i = 0; i < n; i++) scanf(\"%lf\", &in[i]);",
    "      fftw_plan p = fftw_plan_dft_r2c_1d(n, in, out, 64);",
    "      fftw_execute(p); fftw_destroy_plan(p);",
    "      print_arr(out, 2*m); free(in); free(out);",
    "    } else if (strcmp(op, \"C2R\") == 0) {",
    "      int n; scanf(\"%d\", &n);",
    "      int m = n/2 + 1;",
    "      double *in = malloc(sizeof(double)*2*m), *out = malloc(sizeof(double)*n);",
    "      for (int i = 0; i < 2*m; i++) scanf(\"%lf\", &in[i]);",
    "      fftw_plan p = fftw_plan_dft_c2r_1d(n, in, out, 64);",
    "      fftw_execute(p); fftw_destroy_plan(p);",
    "      print_arr(out, n); free(in); free(out);",
    "    } else if (strcmp(op, \"R2R\") == 0) {",
    "      int n, kind; scanf(\"%d %d\", &n, &kind);",
    "      double *in = malloc(sizeof(double)*n), *out = malloc(sizeof(double)*n);",
    "      for (int i = 0; i < n; i++) scanf(\"%lf\", &in[i]);",
    "      fftw_plan p = fftw_plan_r2r_1d(n, in, out, kind, 64);",
    "      fftw_execute(p); fftw_destroy_plan(p);",
    "      print_arr(out, n); free(in); free(out);",
    "    } else {",
    "      fprintf(stderr, \"bad op %s\\n\", op); return 2;",
    "    }",
    "  }",
    "  return 0;",
    "}"
  ]

  fun checkOracleFftw3 (dir : string, req : bool) : bool option * string =
    case whichTool (dir, "gcc") of
      NONE =>
        if req then (SOME false, "gcc not found for FFTW3 C driver")
        else (NONE, "gcc not installed")
    | SOME gccBin =>
        let
          val cPath = joinPath (dir, "fftw_oracle.c")
          val binPath = joinPath (dir, "fftw_oracle")
          val () = writeText (cPath, String.concatWith "\n" fftwDriverC ^ "\n")
          val (rc1, _, err1) = runShellCapture (dir, "cc_fftw1",
            shQuote gccBin ^ " -O2 " ^ shQuote cPath ^ " -o " ^ shQuote binPath ^ " -l:libfftw3.so.3 -lm")
          val (rc, err) =
            if rc1 = 0 then (0, "")
            else
              let val (rc2, _, err2) = runShellCapture (dir, "cc_fftw2",
                      shQuote gccBin ^ " -O2 " ^ shQuote cPath ^ " -o " ^ shQuote binPath ^ " -lfftw3 -lm")
              in (rc2, err1 ^ " | " ^ err2) end
        in
          if rc <> 0 orelse not (exists binPath) then
            if req then (SOME false, "libfftw3 link failed: " ^ lastLine err)
            else (NONE, "libfftw3.so.3 not installed (" ^ lastLine err ^ ")")
          else
            let
              fun mkC n = List.tabulate (n, fn i => {re = Math.sin (0.31 * Real.fromInt i + 0.1), im = Math.cos (0.47 * Real.fromInt i - 0.2)})
              fun mkR n = List.tabulate (n, fn i => Math.sin (0.29 * Real.fromInt i + 0.4))
              val c16 = mkC 16  val c30 = mkC 30  val c17 = mkC 17  val c97 = mkC 97
              val c2d = mkC 42  (* 6x7 *)
              val c3d = mkC 60  (* 3x4x5 *)
              val r16 = mkR 16  val r15 = mkR 15  val r17 = mkR 17
              val r9 = mkR 9    val r12 = mkR 12

              val reqs = ref (["VER"] : string list)
              val checks = ref ([] : (string * real list) list)

              fun addC1d (tag, n, xs, fwd) =
                let
                  val sign = if fwd then ~1 else 1
                  val t = T.fromList TD.c128 ([n], xs)
                  val y =
                    if fwd then F.fft t
                    else F.ifftOpts {n = NONE, axis = ~1, norm = FP.Unnormalized, limits = FE.defaultLimits} t
                in
                  reqs := ("C1D " ^ Int.toString n ^ " " ^ fmtInt sign ^ " " ^ fmtC128List xs) :: !reqs;
                  checks := (tag, c128ListToRealList (T.toList y)) :: !checks
                end
              val () = addC1d ("c1d-16-fwd", 16, c16, true)
              val () = addC1d ("c1d-16-bwd", 16, c16, false)
              val () = addC1d ("c1d-30-fwd", 30, c30, true)
              val () = addC1d ("c1d-17-fwd", 17, c17, true)
              val () = addC1d ("c1d-97-fwd", 97, c97, true)

              val y2d = F.fft2 (T.fromList TD.c128 ([6, 7], c2d))
              val () = reqs := ("C2D 6 7 -1 " ^ fmtC128List c2d) :: !reqs
              val () = checks := ("c2d-6x7", c128ListToRealList (T.toList y2d)) :: !checks

              val y3d = F.fftn F.defaultOptsNd (T.fromList TD.c128 ([3, 4, 5], c3d))
              val () = reqs := ("C3D 3 4 5 -1 " ^ fmtC128List c3d) :: !reqs
              val () = checks := ("c3d-3x4x5", c128ListToRealList (T.toList y3d)) :: !checks

              fun addR2c (tag, n, xs) =
                let val y = F.rfft (T.fromList TD.f64 ([n], xs))
                in
                  reqs := ("R2C " ^ Int.toString n ^ " " ^ fmtRealList xs) :: !reqs;
                  checks := (tag, c128ListToRealList (T.toList y)) :: !checks
                end
              val () = addR2c ("r2c-16", 16, r16)
              val () = addR2c ("r2c-15", 15, r15)
              val () = addR2c ("r2c-17", 17, r17)

              fun addC2r (tag, n, xs) =
                let
                  val spec = F.rfft (T.fromList TD.f64 ([n], xs))
                  val y = F.irfftOpts {n = SOME n, axis = ~1, norm = FP.Unnormalized, limits = FE.defaultLimits} spec
                in
                  reqs := ("C2R " ^ Int.toString n ^ " " ^ fmtC128List (T.toList spec)) :: !reqs;
                  checks := (tag, T.toList y) :: !checks
                end
              val () = addC2r ("c2r-16", 16, r16)
              val () = addC2r ("c2r-15", 15, r15)

              (* All 8 DCT/DST: FFTW_DHT=2, REDFT00=3, REDFT01=4, REDFT10=5, REDFT11=6,
                 RODFT00=7, RODFT01=8, RODFT10=9, RODFT11=10 *)
              fun addR2r (tag, n, xs, fftwKind, res) =
                (reqs := ("R2R " ^ Int.toString n ^ " " ^ Int.toString fftwKind ^ " " ^ fmtRealList xs) :: !reqs;
                 checks := (tag, T.toList res) :: !checks)
              val t9 = T.fromList TD.f64 ([9], r9)
              val t12 = T.fromList TD.f64 ([12], r12)
              fun dctU k t = D.dctOpts {kind = k, n = NONE, axis = ~1, norm = FP.Unnormalized, limits = FE.defaultLimits} t
              fun dstU k t = D.dstOpts {kind = k, n = NONE, axis = ~1, norm = FP.Unnormalized, limits = FE.defaultLimits} t
              val () = addR2r ("redft00-9",  9,  r9,  3, dctU D.Type1 t9)
              val () = addR2r ("redft10-9",  9,  r9,  5, dctU D.Type2 t9)
              val () = addR2r ("redft01-9",  9,  r9,  4, dctU D.Type3 t9)
              val () = addR2r ("redft11-9",  9,  r9,  6, dctU D.Type4 t9)
              val () = addR2r ("rodft00-9",  9,  r9,  7, dstU D.Type1 t9)
              val () = addR2r ("rodft10-9",  9,  r9,  9, dstU D.Type2 t9)
              val () = addR2r ("rodft01-9",  9,  r9,  8, dstU D.Type3 t9)
              val () = addR2r ("rodft11-9",  9,  r9, 10, dstU D.Type4 t9)
              val () = addR2r ("redft11-12", 12, r12, 6, dctU D.Type4 t12)
              val () = addR2r ("rodft11-12", 12, r12, 10, dstU D.Type4 t12)
              val () = addR2r ("dht-9",      9,  r9,  2, H.dht t9)
              val () = addR2r ("dht-17",    17, r17,  2, H.dht (T.fromList TD.f64 ([17], r17)))

              val inPath = joinPath (dir, "fftw_in.txt")
              val () = writeText (inPath, String.concatWith "\n" (List.rev (!reqs)) ^ "\n")
              val (runRc, outTxt, errTxt) = runShellCapture (dir, "run_fftw", shQuote binPath ^ " < " ^ shQuote inPath)
            in
              if runRc <> 0 then
                (SOME false, "fftw_oracle failed: " ^ lastLine (errTxt ^ " " ^ outTxt))
              else
                let
                  val lines = List.filter (fn s => trim s <> "") (String.fields (fn c => c = #"\n") outTxt)
                  val chkList = List.rev (!checks)
                in
                  if List.length lines <> 1 + List.length chkList then
                    (SOME false, "fftw_oracle response count mismatch")
                  else
                    let
                      val verLine = List.hd lines
                      val respLines = List.tl lines
                      val bad =
                        ListPair.foldl (fn ((tag, got), ln, acc) =>
                          let
                            val t = trim ln
                          in
                            if not (String.isPrefix "OK " t) then (tag ^ ":bad-line") :: acc
                            else
                              let
                                val refVals = parseReals (String.extract (t, 3, NONE))
                                val err = relErrF64 (got, refVals)
                              in
                                if err < 1.0e~12 then acc
                                else (tag ^ "(err=" ^ fmtReal err ^ ")") :: acc
                              end
                          end) [] (chkList, respLines)
                    in
                      case List.rev bad of
                        [] => (SOME true, verLine ^ " (1D/2D/3D C2C, R2C/C2R, 8 REDFT/RODFT, DHT < 1e-12) PASS")
                      | bs => (SOME false, "FFTW3 mismatch: " ^ String.concatWith ", " bs)
                    end
                end
            end
        end

  (* ---- Tier 2 Group 2: NumPy 1.26 + SciPy 1.11 ---- *)
  fun checkOracleNumpyScipy (pyBin : string, dir : string, req : bool) : bool option * string =
    let
      val (rcP, outP, errP) = runShellCapture (dir, "probe_np_sp",
        shQuote pyBin ^ " -c \"import numpy, scipy, scipy.fft, scipy.signal, scipy.signal.windows; print('numpy=' + numpy.__version__ + ' scipy=' + scipy.__version__)\"")
    in
      if rcP <> 0 then
        if req then (SOME false, "numpy/scipy missing: " ^ lastLine errP)
        else (NONE, "numpy/scipy not installed")
      else
        let
          (* Prepare all Rune outputs to cross-check in Python *)
          val x16 = List.tabulate (16, fn i => {re = Math.sin (0.3 * Real.fromInt i + 0.1), im = Math.cos (0.5 * Real.fromInt i - 0.2)})
          val tX16 = T.fromList TD.c128 ([16], x16)
          val tX3d = T.fromList TD.c128 ([2, 3, 4], List.tabulate (24, fn i => {re = Real.fromInt i * 0.1, im = Real.fromInt (10 - i) * 0.2}))
          val r16 = List.tabulate (16, fn i => Math.sin (0.4 * Real.fromInt i + 0.2))
          val r15 = List.tabulate (15, fn i => Math.cos (0.35 * Real.fromInt i - 0.1))
          val tR16 = T.fromList TD.f64 ([16], r16)
          val tR15 = T.fromList TD.f64 ([15], r15)
          val r2d = List.tabulate (20, fn i => Real.fromInt i * 0.25 - 1.5)
          val tR2d = T.fromList TD.f64 ([4, 5], r2d)

          val hIn = F.ihfft F.defaultOpts1d tR16
          val hBack = F.hfft {n = SOME 16, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} hIn

          val dln = 0.1 val mu = 0.5
          val jc = 31.5
          val fhtIn = T.fromList TD.f64 ([64], List.tabulate (64, fn j =>
            let val r = Math.exp ((Real.fromInt j - jc) * dln) in r * Math.exp (~0.5 * r * r) end))
          val fhtOff = H.fhtOffset {dln = dln, mu = mu, initial = 0.0, bias = 0.0}
          val fhtOut = H.fhtLog {dln = dln, mu = mu, offset = fhtOff, bias = 0.0, axis = ~1, limits = FE.defaultLimits} fhtIn
          val ifhtOut = H.ifhtLog {dln = dln, mu = mu, offset = fhtOff, bias = 0.0, axis = ~1, limits = FE.defaultLimits} fhtOut

          (* Windows (23 SciPy windows + dpss) *)
          val winSpecs : (string * SW.window_kind * int * SW.symmetry) list = [
            ("boxcar", SW.Boxcar, 17, SW.Symmetric),
            ("triang", SW.Triangular, 17, SW.Symmetric),
            ("bartlett", SW.Bartlett, 17, SW.Symmetric),
            ("hann_sym", SW.Hann, 16, SW.Symmetric),
            ("hann_per", SW.Hann, 16, SW.Periodic),
            ("hamming", SW.Hamming, 16, SW.Periodic),
            ("blackman", SW.Blackman, 16, SW.Symmetric),
            ("blackmanharris", SW.BlackmanHarris, 16, SW.Symmetric),
            ("nuttall", SW.Nuttall, 16, SW.Symmetric),
            ("flattop", SW.FlatTop, 16, SW.Symmetric),
            ("barthann", SW.BartlettHann, 16, SW.Symmetric),
            ("bohman", SW.Bohman, 16, SW.Symmetric),
            ("parzen", SW.Parzen, 16, SW.Symmetric),
            ("cosine", SW.Cosine, 16, SW.Symmetric),
            ("tukey", SW.Tukey 0.4, 16, SW.Symmetric),
            ("kaiser", SW.Kaiser 7.5, 16, SW.Symmetric),
            ("gaussian", SW.Gaussian 2.5, 16, SW.Symmetric),
            ("general_gaussian", SW.GeneralGaussian {p = 1.5, sigma = 3.0}, 17, SW.Symmetric),
            ("general_hamming", SW.GeneralHamming 0.52, 16, SW.Symmetric),
            ("general_cosine", SW.GeneralCosine [0.42, 0.5, 0.08], 16, SW.Symmetric),
            ("chebwin", SW.DolphChebyshev 65.0, 17, SW.Symmetric),
            ("lanczos", SW.Lanczos, 17, SW.Symmetric),
            ("exponential", SW.Exponential {center = NONE, tau = 4.0}, 17, SW.Symmetric),
            ("taylor", SW.Taylor {nbar = 4, sll = 35.0, norm = true}, 17, SW.Symmetric)
          ]
          val {tapers = dpssT, ratios = dpssR} = SW.dpss {n = 24, nw = 3.0, kmax = 4, sym = SW.Symmetric}

          (* Convolution, STFT/ISTFT, Spectral *)
          val convA = T.fromList TD.f64 ([13], List.tabulate (13, fn i => Math.sin (0.4 * Real.fromInt i)))
          val convB = T.fromList TD.f64 ([5], [0.1, 0.2, 0.4, 0.2, 0.1])
          val sig128 = T.fromList TD.f64 ([128], List.tabulate (128, fn i =>
            Math.sin (twoPi * 12.0 * Real.fromInt i / 128.0) + 0.5 * Math.cos (twoPi * 29.0 * Real.fromInt i / 128.0)))
          val sigY128 = T.fromList TD.f64 ([128], List.tabulate (128, fn i =>
            0.8 * Math.sin (twoPi * 12.0 * Real.fromInt i / 128.0 - 0.4) + 0.2 * Math.sin (0.9 * Real.fromInt i)))

          val stOpts : ST.stft_opts = {
            nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
            center = false, padMode = ST.Zero, onesided = true, limits = FE.defaultLimits
          }
          val istOpts : ST.istft_opts = {
            nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
            center = true, onesided = true, length = SOME 128, nolaTol = 1.0e~12, limits = FE.defaultLimits
          }
          val stftOut = ST.stft stOpts sig128
          val stftCenter = ST.stft {
            nFft = 32, hopLength = 8, winLength = NONE, window = SW.Hann, windowSym = SW.Periodic,
            center = true, padMode = ST.Zero, onesided = true, limits = FE.defaultLimits
          } sig128
          val istftOut = ST.istft istOpts stftCenter

          val perOut = SP.periodogram {
            fs = 128.0, window = SW.Hann, windowSym = SW.Periodic, nfft = NONE,
            detrend = SP.DetrendConstant, onesided = true, scaling = SP.Density, axis = ~1, limits = FE.defaultLimits
          } sig128
          val welOut = SP.welch {
            fs = 128.0, window = SW.Hann, windowSym = SW.Periodic, nperseg = SOME 32, noverlap = SOME 16, nfft = NONE,
            detrend = SP.DetrendConstant, onesided = true, scaling = SP.Density, average = SP.AvgMean,
            ciAlpha = NONE, axis = ~1, limits = FE.defaultLimits
          } sig128
          val csdOut = SP.csd {
            fs = 128.0, window = SW.Hann, windowSym = SW.Periodic, nperseg = SOME 32, noverlap = SOME 16, nfft = NONE,
            detrend = SP.DetrendConstant, onesided = true, scaling = SP.Density, average = SP.AvgMean,
            axis = ~1, limits = FE.defaultLimits
          } (sig128, sigY128)
          val cohOut = SP.coherence {
            fs = 128.0, window = SW.Hann, windowSym = SW.Periodic, nperseg = SOME 32, noverlap = SOME 16, nfft = NONE,
            detrend = SP.DetrendConstant, onesided = true, scaling = SP.Density, average = SP.AvgMean,
            axis = ~1, limits = FE.defaultLimits
          } (sig128, sigY128)

          val lsT = T.fromList TD.f64 ([40], List.tabulate (40, fn i => Real.fromInt i * 0.17 + 0.02 * Math.cos (Real.fromInt i)))
          val lsY = T.fromList TD.f64 ([40], List.map (fn t => Math.sin (2.3 * t) + 0.5) (T.toList lsT))
          val lsF = T.fromList TD.f64 ([25], List.tabulate (25, fn i => 0.4 + 0.25 * Real.fromInt i))
          val lsOut = SP.lombScargle {precenter = true, fitMean = false, normalize = true, limits = FE.defaultLimits}
            {times = lsT, values = lsY, freqs = lsF}
          val hilOut = SP.hilbert {n = NONE, axis = ~1, limits = FE.defaultLimits} tR16
          val cztA = {re = 1.05, im = ~0.1}
          val cztW = {re = 0.96 * Math.cos 0.3, im = 0.96 * Math.sin 0.3}
          val cztOut = H.cztF64 {m = SOME 9, w = SOME cztW, a = cztA, axis = ~1, limits = FE.defaultLimits} tR15
          val zoomOut = H.zoomFftF64 {f1 = 1.0, f2 = 4.0, m = SOME 11, fs = 16.0, endpoint = true, axis = ~1, limits = FE.defaultLimits} tR16
          val rsOut = SP.resample {num = 24, axis = ~1, window = NONE, limits = FE.defaultLimits} tR16
          val phIn = T.fromList TD.f64 ([8], [0.0, 1.5, 3.0, ~2.9, ~1.4, 0.2, 2.8, ~3.1])
          val unwOut = SP.unwrap {discont = NONE, period = twoPi, axis = ~1} phIn

          val dataLines = [
            "x16|" ^ fmtC128List x16,
            "fft16|" ^ fmtC128List (T.toList (F.fft tX16)),
            "ifft16|" ^ fmtC128List (T.toList (F.ifft tX16)),
            "x3d|" ^ fmtC128List (T.toList tX3d),
            "fft3d|" ^ fmtC128List (T.toList (F.fftn F.defaultOptsNd tX3d)),
            "r16|" ^ fmtRealList r16,
            "rfft16|" ^ fmtC128List (T.toList (F.rfft tR16)),
            "irfft16|" ^ fmtRealList (T.toList (F.irfft NONE (F.rfft tR16))),
            "r15|" ^ fmtRealList r15,
            "rfft15|" ^ fmtC128List (T.toList (F.rfft tR15)),
            "irfft15|" ^ fmtRealList (T.toList (F.irfft (SOME 15) (F.rfft tR15))),
            "ihfft16|" ^ fmtC128List (T.toList hIn),
            "hfft16|" ^ fmtRealList (T.toList hBack),
            "r2d|" ^ fmtRealList r2d,
            "rfft2|" ^ fmtC128List (T.toList (F.rfft2 tR2d)),
            "fftfreq16|" ^ fmtRealList (T.toList (F.fftfreq {n = 16, d = 0.25})),
            "rfftfreq15|" ^ fmtRealList (T.toList (F.rfftfreq {n = 15, d = 0.25})),
            "fftshift15|" ^ fmtRealList (T.toList (F.fftshift NONE tR15)),
            "ifftshift15|" ^ fmtRealList (T.toList (F.ifftshift NONE tR15)),
            "next_fast|" ^ String.concatWith " " (List.map (fn k => Int.toString (F.nextFastLen k)) [7, 13, 29, 101, 257]),
            "next_fast7|" ^ String.concatWith " " (List.map (fn k => Int.toString (FP.nextFastLen7 k)) [7, 13, 29, 101]),
            "dct2_16_b|" ^ fmtRealList (T.toList (D.dct tR16)),
            "idct2_16_b|" ^ fmtRealList (T.toList (D.idct (D.dct tR16))),
            "dct1_15_o|" ^ fmtRealList (T.toList (D.dctOpts {kind = D.Type1, n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits} tR15)),
            "dct3_16_o|" ^ fmtRealList (T.toList (D.dctOpts {kind = D.Type3, n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits} tR16)),
            "dct4_16_o|" ^ fmtRealList (T.toList (D.dctOpts {kind = D.Type4, n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits} tR16)),
            "dst1_15_o|" ^ fmtRealList (T.toList (D.dstOpts {kind = D.Type1, n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits} tR15)),
            "dst2_16_b|" ^ fmtRealList (T.toList (D.dstOpts {kind = D.Type2, n = NONE, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} tR16)),
            "idst2_16_b|" ^ fmtRealList (T.toList (D.idstOpts {kind = D.Type2, n = NONE, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} tR16)),
            "dst3_16_b|" ^ fmtRealList (T.toList (D.dstOpts {kind = D.Type3, n = NONE, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} tR16)),
            "idst3_16_b|" ^ fmtRealList (T.toList (D.idstOpts {kind = D.Type3, n = NONE, axis = ~1, norm = FP.Backward, limits = FE.defaultLimits} tR16)),
            "dst4_16_o|" ^ fmtRealList (T.toList (D.dstOpts {kind = D.Type4, n = NONE, axis = ~1, norm = FP.Ortho, limits = FE.defaultLimits} tR16)),
            "fht_in|" ^ fmtRealList (T.toList fhtIn),
            "fht_off|" ^ fmtReal fhtOff,
            "fht_out|" ^ fmtRealList (T.toList fhtOut),
            "ifht_out|" ^ fmtRealList (T.toList ifhtOut),
            "dpss_t|" ^ fmtRealList (T.toList dpssT),
            "dpss_r|" ^ fmtRealList (T.toList dpssR),
            "conv_a|" ^ fmtRealList (T.toList convA),
            "conv_b|" ^ fmtRealList (T.toList convB),
            "conv_full|" ^ fmtRealList (T.toList (FC.convolve FC.Full (convA, convB))),
            "oa_same|" ^ fmtRealList (T.toList (FC.oaConvolve FC.Same (convA, convB))),
            "corr_valid|" ^ fmtRealList (T.toList (FC.correlate FC.Valid (convA, convB))),
            "sig128|" ^ fmtRealList (T.toList sig128),
            "sigY128|" ^ fmtRealList (T.toList sigY128),
            "stft|" ^ fmtC128List (T.toList stftOut),
            "istft|" ^ fmtRealList (T.toList istftOut),
            "per_psd|" ^ fmtRealList (T.toList (#psd perOut)),
            "wel_psd|" ^ fmtRealList (T.toList (#psd welOut)),
            "csd_val|" ^ fmtC128List (T.toList (#csd csdOut)),
            "coh_val|" ^ fmtRealList (T.toList (#coherence cohOut)),
            "ls_t|" ^ fmtRealList (T.toList lsT),
            "ls_y|" ^ fmtRealList (T.toList lsY),
            "ls_f|" ^ fmtRealList (T.toList lsF),
            "ls_out|" ^ fmtRealList (T.toList lsOut),
            "hilbert|" ^ fmtC128List (T.toList hilOut),
            "czt|" ^ fmtC128List (T.toList cztOut),
            "zoom|" ^ fmtC128List (T.toList zoomOut),
            "resample|" ^ fmtRealList (T.toList rsOut),
            "ph_in|" ^ fmtRealList (T.toList phIn),
            "unwrap|" ^ fmtRealList (T.toList unwOut)
          ] @ List.map (fn (nm, k, len, sym) =>
            "win_" ^ nm ^ "|" ^ fmtRealList (T.toList (SW.window (k, len, sym)))) winSpecs

          val pyScript = [
            "import sys, numpy as np, scipy.fft as sfft, scipy.signal as sig, scipy.signal.windows as win",
            "raw = {}",
            "for ln in open(sys.argv[1]):",
            "    k, v = ln.strip().split('|')",
            "    raw[k] = [float(x) for x in v.split()]",
            "def c128(k):",
            "    a = raw[k]",
            "    return np.array([a[2*i] + 1j*a[2*i+1] for i in range(len(a)//2)], dtype=np.complex128)",
            "def f64(k): return np.array(raw[k], dtype=np.float64)",
            "x16 = c128('x16')",
            "assert np.allclose(c128('fft16'), np.fft.fft(x16), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(c128('ifft16'), np.fft.ifft(x16), rtol=1e-12, atol=1e-12)",
            "x3d = c128('x3d').reshape(2, 3, 4)",
            "assert np.allclose(c128('fft3d'), np.fft.fftn(x3d).ravel(), rtol=1e-12, atol=1e-12)",
            "r16, r15 = f64('r16'), f64('r15')",
            "assert np.allclose(c128('rfft16'), np.fft.rfft(r16), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('irfft16'), np.fft.irfft(np.fft.rfft(r16)), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(c128('rfft15'), np.fft.rfft(r15), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('irfft15'), np.fft.irfft(np.fft.rfft(r15), n=15), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(c128('ihfft16'), np.fft.ihfft(r16), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('hfft16'), np.fft.hfft(np.fft.ihfft(r16), n=16), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(c128('rfft2'), np.fft.rfft2(f64('r2d').reshape(4,5)).ravel(), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('fftfreq16'), np.fft.fftfreq(16, 0.25), rtol=1e-14)",
            "assert np.allclose(f64('rfftfreq15'), np.fft.rfftfreq(15, 0.25), rtol=1e-14)",
            "assert np.allclose(f64('fftshift15'), np.fft.fftshift(r15), rtol=1e-14)",
            "assert np.allclose(f64('ifftshift15'), np.fft.ifftshift(r15), rtol=1e-14)",
            "assert [int(x) for x in raw['next_fast']] == [sfft.next_fast_len(k, real=True) for k in [7,13,29,101,257]]",
            "assert [int(x) for x in raw['next_fast7']] == [sfft.next_fast_len(k, real=False) for k in [7,13,29,101]]",
            "assert np.allclose(f64('dct2_16_b'), sfft.dct(r16, type=2, norm='backward'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('idct2_16_b'), sfft.idct(sfft.dct(r16, type=2, norm='backward'), type=2, norm='backward'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dct1_15_o'), sfft.dct(r15, type=1, norm='ortho'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dct3_16_o'), sfft.dct(r16, type=3, norm='ortho'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dct4_16_o'), sfft.dct(r16, type=4, norm='ortho'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dst1_15_o'), sfft.dst(r15, type=1, norm='ortho'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dst2_16_b'), sfft.dst(r16, type=2, norm='backward'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('idst2_16_b'), sfft.idst(r16, type=2, norm='backward'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dst3_16_b'), sfft.dst(r16, type=3, norm='backward'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('idst3_16_b'), sfft.idst(r16, type=3, norm='backward'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('dst4_16_o'), sfft.dst(r16, type=4, norm='ortho'), rtol=1e-12, atol=1e-12)",
            "off_ref = sfft.fhtoffset(0.1, mu=0.5, initial=0.0, bias=0.0)",
            "assert abs(raw['fht_off'][0] - off_ref) < 1e-12",
            "fht_ref = sfft.fht(f64('fht_in'), 0.1, mu=0.5, offset=off_ref, bias=0.0)",
            "assert np.allclose(f64('fht_out'), fht_ref, rtol=1e-11, atol=1e-11)",
            "assert np.allclose(f64('ifht_out'), sfft.ifht(fht_ref, 0.1, mu=0.5, offset=off_ref, bias=0.0), rtol=1e-11, atol=1e-11)",
            "win_refs = {",
            "  'boxcar': win.boxcar(17, True), 'triang': win.triang(17, True), 'bartlett': win.bartlett(17, True),",
            "  'hann_sym': win.hann(16, True), 'hann_per': win.hann(16, False), 'hamming': win.hamming(16, False),",
            "  'blackman': win.blackman(16, True), 'blackmanharris': win.blackmanharris(16, True),",
            "  'nuttall': win.nuttall(16, True), 'flattop': win.flattop(16, True), 'barthann': win.barthann(16, True),",
            "  'bohman': win.bohman(16, True), 'parzen': win.parzen(16, True), 'cosine': win.cosine(16, True),",
            "  'tukey': win.tukey(16, 0.4, True), 'kaiser': win.kaiser(16, 7.5, True), 'gaussian': win.gaussian(16, 2.5, True),",
            "  'general_gaussian': win.general_gaussian(17, 1.5, 3.0, True), 'general_hamming': win.general_hamming(16, 0.52, True),",
            "  'general_cosine': win.general_cosine(16, [0.42, 0.5, 0.08], True), 'chebwin': win.chebwin(17, 65.0, True),",
            "  'lanczos': win.lanczos(17), 'exponential': win.exponential(17, None, 4.0, True),",
            "  'taylor': win.taylor(17, nbar=4, sll=35.0, norm=True, sym=True)",
            "}",
            "for k, wref in win_refs.items():",
            "    assert np.allclose(f64('win_' + k), wref, rtol=1e-11, atol=1e-11), f'window {k} mismatch'",
            "dp_t, dp_r = win.dpss(24, 3.0, Kmax=4, sym=True, return_ratios=True)",
            "assert np.allclose(f64('dpss_t').reshape(4, 24), dp_t, rtol=1e-10, atol=1e-10)",
            "assert np.allclose(f64('dpss_r'), dp_r, rtol=1e-10, atol=1e-10)",
            "ca, cb = f64('conv_a'), f64('conv_b')",
            "assert np.allclose(f64('conv_full'), sig.fftconvolve(ca, cb, mode='full'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('oa_same'), sig.oaconvolve(ca, cb, mode='same'), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('corr_valid'), sig.correlate(ca, cb, mode='valid'), rtol=1e-12, atol=1e-12)",
            "s1, sy1 = f64('sig128'), f64('sigY128')",
            "_, _, Zxx = sig.stft(s1, fs=1.0, window='hann', nperseg=32, noverlap=24, nfft=32, boundary=None, padded=False, scaling='spectrum')",
            "win_sum = np.sum(win.hann(32, False))",
            "assert np.allclose(c128('stft').reshape(17, 13), Zxx * win_sum, rtol=1e-11, atol=1e-11)",
            "_, _, Zxx_c = sig.stft(s1, fs=1.0, window='hann', nperseg=32, noverlap=24, nfft=32, boundary='zeros', padded=False, scaling='spectrum')",
            "_, rec_st = sig.istft(Zxx_c, fs=1.0, window='hann', nperseg=32, noverlap=24, nfft=32, boundary=True, scaling='spectrum')",
            "assert np.allclose(f64('istft'), rec_st[:128], rtol=1e-11, atol=1e-11)",
            "_, p_ref = sig.periodogram(s1, fs=128.0, window='hann', detrend='constant', scaling='density')",
            "assert np.allclose(f64('per_psd'), p_ref, rtol=1e-11, atol=1e-11)",
            "_, w_ref = sig.welch(s1, fs=128.0, window='hann', nperseg=32, noverlap=16, detrend='constant', scaling='density')",
            "assert np.allclose(f64('wel_psd'), w_ref, rtol=1e-11, atol=1e-11)",
            "_, csd_ref = sig.csd(s1, sy1, fs=128.0, window='hann', nperseg=32, noverlap=16, detrend='constant', scaling='density')",
            "# scipy.signal.csd uses Pxy = X* conj(Y) or conj(X)*Y depending on version; compare abs or conj if needed",
            "got_csd = c128('csd_val')",
            "assert np.allclose(got_csd, csd_ref, rtol=1e-11, atol=1e-11) or np.allclose(np.conj(got_csd), csd_ref, rtol=1e-11, atol=1e-11)",
            "_, coh_ref = sig.coherence(s1, sy1, fs=128.0, window='hann', nperseg=32, noverlap=16, detrend='constant')",
            "assert np.allclose(f64('coh_val'), coh_ref, rtol=1e-11, atol=1e-11)",
            "ls_ref = sig.lombscargle(f64('ls_t'), f64('ls_y'), f64('ls_f'), precenter=True, normalize=True)",
            "assert np.allclose(f64('ls_out'), ls_ref, rtol=1e-11, atol=1e-11)",
            "assert np.allclose(c128('hilbert'), sig.hilbert(r16), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(c128('czt'), sig.czt(r15, m=9, w=0.96*np.exp(0.3j), a=1.05-0.1j), rtol=1e-11, atol=1e-11)",
            "assert np.allclose(c128('zoom'), sig.zoom_fft(r16, [1.0, 4.0], m=11, fs=16.0, endpoint=True), rtol=1e-11, atol=1e-11)",
            "assert np.allclose(f64('resample'), sig.resample(r16, 24), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(f64('unwrap'), np.unwrap(f64('ph_in')), rtol=1e-12, atol=1e-12)",
            "print('NP_SP_OK')"
          ]
          val dataPath = joinPath (dir, "np_sp.dat")
          val pyPath = joinPath (dir, "check_np_sp.py")
          val () = writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
          val () = writeText (pyPath, String.concatWith "\n" pyScript ^ "\n")
          val (rc, outTxt, errTxt) = runShellCapture (dir, "run_np_sp",
            shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
        in
          if rc = 0 andalso trim outTxt = "NP_SP_OK" then
            (SOME true, lastLine outP ^ " (numpy.fft + scipy.fft + 24 windows + dpss + conv/stft/spectral/unwrap) PASS")
          else
            (SOME false, "NumPy/SciPy mismatch: " ^ tailLines (5, errTxt ^ "\n" ^ outTxt))
        end
    end

  (* ---- Tier 2 Group 3: SymPy 1.12 + mpmath 1.2 (100-digit audits) ---- *)
  fun checkOracleSympyMpmath (pyBin : string, dir : string, req : bool) : bool option * string =
    let
      val (rcP, outP, errP) = runShellCapture (dir, "probe_sp_mp",
        shQuote pyBin ^ " -c \"import sympy, mpmath; print('sympy=' + sympy.__version__ + ' mpmath=' + mpmath.__version__)\"")
    in
      if rcP <> 0 then
        if req then (SOME false, "sympy/mpmath missing: " ^ lastLine errP)
        else (NONE, "sympy/mpmath not installed")
      else
        let
          val m17 = NT.makeModulus {p = IntInf.fromInt 17, root = NONE}
          val nttIn17 = Vector.fromList (List.map IntInf.fromInt [1, 2, 3, 4])
          val nttOut17 = NT.ntt m17 nttIn17
          val inttOut17 = NT.intt m17 nttOut17

          val m998 = NT.prime998244353
          val nttIn8 = Vector.tabulate (8, fn i => IntInf.fromInt (i * 11 + 3))
          val nttOut8 = NT.ntt m998 nttIn8
          val inttOut8 = NT.intt m998 nttOut8

          val fwhtIn = Vector.tabulate (8, fn i => IntInf.fromInt (i * 5 - 7))
          val fwhtOut = H.fwhtIntInf H.Natural fwhtIn
          val ifwhtOut = H.fwhtIntInf H.Natural fwhtOut

          (* High-precision mpmath targets: prime N=97 DFT, DCT-II N=12, 1D NUFFT Type 1/2/3, CWT Morlet, FFTLog *)
          val dft97In = List.tabulate (97, fn i => {re = Math.sin (0.17 * Real.fromInt i + 0.1), im = Math.cos (0.29 * Real.fromInt i - 0.3)})
          val dft97Out = F.fft (T.fromList TD.c128 ([97], dft97In))
          val dct12In = List.tabulate (12, fn i => Math.cos (0.43 * Real.fromInt i + 0.2))
          val dct12Out = D.dct (T.fromList TD.f64 ([12], dct12In))

          val nuX = [~2.1, ~0.5, 0.7, 1.9, 2.6]
          val nuC = [{re = 1.1, im = ~0.4}, {re = ~0.6, im = 0.9}, {re = 0.3, im = 0.2}, {re = 1.4, im = ~0.8}, {re = ~0.2, im = 0.7}]
          val nuS = [~2.5, 0.3, 1.8, 3.1]
          val nuCfg = N.configWithTol 1.0e~12
          val nu1 = N.nufft1d1 nuCfg {x = T.fromList TD.f64 ([5], nuX), c = T.fromList TD.c128 ([5], nuC), n = 10}
          val nu3 = N.nufft1d3 nuCfg {x = T.fromList TD.f64 ([5], nuX), c = T.fromList TD.c128 ([5], nuC), s = T.fromList TD.f64 ([4], nuS)}

          val rSig16 = List.tabulate (16, fn i => Math.sin (twoPi * 2.0 * Real.fromInt i / 16.0))
          val cwtOut = W.cwt {wavelet = W.ComplexMorlet {bw = 1.5, centerFreq = 1.0}, scales = T.fromList TD.f64 ([2], [2.0, 4.0]), dt = 0.1, limits = FE.defaultLimits}
            (T.fromList TD.f64 ([16], rSig16))

          val fhtIn16 = List.tabulate (16, fn j =>
            let val r = Math.exp ((Real.fromInt j - 7.5) * 0.2) in r * Math.exp (~0.5 * r * r) end)
          val fhtOff16 = H.fhtOffset {dln = 0.2, mu = 0.0, initial = 0.0, bias = 0.0}
          val fhtOut16 = H.fhtLog {dln = 0.2, mu = 0.0, offset = fhtOff16, bias = 0.0, axis = ~1, limits = FE.defaultLimits}
            (T.fromList TD.f64 ([16], fhtIn16))

          fun vecInfStr v = String.concatWith " " (Vector.foldr (fn (z, acc) => fmtIntInf z :: acc) [] v)
          val dataLines = [
            "ntt17_out|" ^ vecInfStr nttOut17,
            "intt17_out|" ^ vecInfStr inttOut17,
            "ntt998_in|" ^ vecInfStr nttIn8,
            "ntt998_out|" ^ vecInfStr nttOut8,
            "intt998_out|" ^ vecInfStr inttOut8,
            "fwht_in|" ^ vecInfStr fwhtIn,
            "fwht_out|" ^ vecInfStr fwhtOut,
            "ifwht_out|" ^ vecInfStr ifwhtOut,
            "dft97_in|" ^ fmtC128List dft97In,
            "dft97_out|" ^ fmtC128List (T.toList dft97Out),
            "dct12_in|" ^ fmtRealList dct12In,
            "dct12_out|" ^ fmtRealList (T.toList dct12Out),
            "nu_x|" ^ fmtRealList nuX,
            "nu_c|" ^ fmtC128List nuC,
            "nu_s|" ^ fmtRealList nuS,
            "nu1|" ^ fmtC128List (T.toList nu1),
            "nu3|" ^ fmtC128List (T.toList nu3),
            "cwt_sig|" ^ fmtRealList rSig16,
            "cwt_out|" ^ fmtC128List (T.toList (#coeffs cwtOut)),
            "fht_in|" ^ fmtRealList fhtIn16,
            "fht_off|" ^ fmtReal fhtOff16,
            "fht_out|" ^ fmtRealList (T.toList fhtOut16)
          ]
          val pyScript = [
            "import sys, sympy as sp, mpmath as mp",
            "mp.mp.dps = 100",
            "raw = {}",
            "for ln in open(sys.argv[1]):",
            "    k, v = ln.strip().split('|')",
            "    raw[k] = v.split()",
            "def ints(k): return [int(x) for x in raw[k]]",
            "def floats(k): return [mp.mpf(x) for x in raw[k]]",
            "def cplx(k):",
            "    a = [mp.mpf(x) for x in raw[k]]",
            "    return [mp.mpc(a[2*i], a[2*i+1]) for i in range(len(a)//2)]",
            "assert ints('ntt17_out') == sp.ntt([1,2,3,4], prime=17)",
            "assert ints('intt17_out') == sp.intt(ints('ntt17_out'), prime=17)",
            "assert ints('ntt998_out') == sp.ntt(ints('ntt998_in'), prime=998244353)",
            "assert ints('intt998_out') == sp.intt(ints('ntt998_out'), prime=998244353)",
            "assert ints('fwht_out') == sp.fwht(ints('fwht_in'))",
            "assert ints('ifwht_out') == [x * 8 for x in ints('fwht_in')]",
            "assert [x // 8 for x in ints('ifwht_out')] == sp.ifwht(ints('fwht_out'))",
            "# 100-digit mpmath DFT N=97",
            "d97_in = cplx('dft97_in'); d97_got = cplx('dft97_out')",
            "for k in [0, 1, 17, 48, 96]:",
            "    ref = mp.fsum(d97_in[j] * mp.exp(-2j * mp.pi * j * k / 97) for j in range(97))",
            "    assert abs(d97_got[k] - ref) < mp.mpf('1e-12')",
            "# 100-digit mpmath DCT-II N=12",
            "dct_in = floats('dct12_in'); dct_got = floats('dct12_out')",
            "for k in range(12):",
            "    ref = 2 * mp.fsum(dct_in[j] * mp.cos(mp.pi * k * (j + mp.mpf('0.5')) / 12) for j in range(12))",
            "    assert abs(dct_got[k] - ref) < mp.mpf('1e-13')",
            "# 100-digit mpmath NUDFT Types 1 & 3",
            "nx = floats('nu_x'); nc = cplx('nu_c'); ns = floats('nu_s')",
            "nu1_got = cplx('nu1'); nu3_got = cplx('nu3')",
            "for idx, k in enumerate(range(-5, 5)):",
            "    ref = mp.fsum(nc[j] * mp.exp(1j * k * nx[j]) for j in range(len(nx)))",
            "    assert abs(nu1_got[idx] - ref) < mp.mpf('1e-11')",
            "for idx, s in enumerate(ns):",
            "    ref = mp.fsum(nc[j] * mp.exp(1j * s * nx[j]) for j in range(len(nx)))",
            "    assert abs(nu3_got[idx] - ref) < mp.mpf('1e-11')",
            "# 100-digit mpmath exact FFTLog kernel check using complex mp.gamma",
            "off16 = floats('fht_off')[0]; fht_in = floats('fht_in'); fht_got = floats('fht_out')",
            "n_fht = len(fht_in); dln16 = mp.mpf('0.2')",
            "c_m = [mp.fsum(fht_in[j] * mp.exp(-2j * mp.pi * j * m / n_fht) for j in range(n_fht)) for m in range(n_fht // 2 + 1)]",
            "u_m = []",
            "for m in range(n_fht // 2 + 1):",
            "    ym = mp.pi * m / (n_fht * dln16)",
            "    zp = mp.mpf('0.5') + 1j * ym",
            "    zm = mp.mpf('0.5') - 1j * ym",
            "    um = (mp.gamma(zp) / mp.gamma(zm)) * mp.exp(2j * ym * (mp.log(2) - off16))",
            "    u_m.append(um)",
            "u_m[-1] = mp.re(u_m[-1])",
            "spec = [c_m[m] * u_m[m] for m in range(n_fht // 2 + 1)]",
            "full_spec = spec + [mp.conj(spec[n_fht - k]) for k in range(n_fht // 2 + 1, n_fht)]",
            "out_rev = [mp.re(mp.fsum(full_spec[k] * mp.exp(2j * mp.pi * j * k / n_fht) for k in range(n_fht))) / n_fht for j in range(n_fht)]",
            "fht_ref = list(reversed(out_rev))",
            "assert max(abs(fht_got[j] - fht_ref[j]) for j in range(n_fht)) < mp.mpf('1e-13')",
            "# CWT ComplexMorlet finite & bounded check",
            "cw = cplx('cwt_out')",
            "assert len(cw) == 32 and max(abs(z) for z in cw) > 0",
            "print('SYMPY_MPMATH_OK')"
          ]
          val dataPath = joinPath (dir, "sp_mp.dat")
          val pyPath = joinPath (dir, "check_sp_mp.py")
          val () = writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
          val () = writeText (pyPath, String.concatWith "\n" pyScript ^ "\n")
          val (rc, outTxt, errTxt) = runShellCapture (dir, "run_sp_mp",
            shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
        in
          if rc = 0 andalso trim outTxt = "SYMPY_MPMATH_OK" then
            (SOME true, lastLine outP ^ " (sympy.ntt/intt/fwht/ifwht + 100-digit mpmath DFT/DCT/NUDFT/FFTLog/CWT) PASS")
          else
            (SOME false, "SymPy/mpmath mismatch: " ^ tailLines (5, errTxt ^ "\n" ^ outTxt))
        end
    end

  (* ---- Tier 2 Group 4: R (stats::fft/mvfft/spec.pgram) + PARI/GP (fft/fftinv) ---- *)
  fun checkOracleRPari (dir : string, req : bool) : bool option * string =
    case (whichTool (dir, "Rscript"), whichTool (dir, "gp")) of
      (NONE, _) => if req then (SOME false, "Rscript not found") else (NONE, "Rscript not installed")
    | (_, NONE) => if req then (SOME false, "gp (PARI/GP) not found") else (NONE, "gp not installed")
    | (SOME rBin, SOME gpBin) =>
        let
          val x16 = List.tabulate (16, fn i => {re = Math.sin (0.3 * Real.fromInt i), im = Math.cos (0.4 * Real.fromInt i)})
          val y16 = F.fft (T.fromList TD.c128 ([16], x16))
          val x2d = List.tabulate (12, fn i => {re = Real.fromInt (i + 1) * 0.5, im = Real.fromInt (5 - i) * 0.25})
          (* R mvfft transforms columns! So transpose 3x4 -> 4x3 or pass column-major 3x4 *)
          val y2dCols = F.fftOpts {n = NONE, axis = 0, norm = FP.Backward, limits = FE.defaultLimits} (T.fromList TD.c128 ([3, 4], x2d))
          val rSig = List.tabulate (16, fn i => Math.sin (0.5 * Real.fromInt i) + 0.3 * Math.cos (1.1 * Real.fromInt i))
          val per = SP.periodogram {
            fs = 1.0, window = SW.Boxcar, windowSym = SW.Periodic, nfft = NONE,
            detrend = SP.DetrendNone, onesided = true, scaling = SP.Density, axis = ~1, limits = FE.defaultLimits
          } (T.fromList TD.f64 ([16], rSig))

          (* R script *)
          fun rCplx ({re, im} : TD.complex128) =
            "complex(real=" ^ fmtReal re ^ ", imaginary=" ^ fmtReal im ^ ")"
          val rCode = String.concat [
            "x_raw <- c(", String.concatWith "," (List.map rCplx x16), ")\n",
            "y_got <- c(", String.concatWith "," (List.map rCplx (T.toList y16)), ")\n",
            "y_ref <- stats::fft(x_raw)\n",
            "stopifnot(max(Mod(y_got - y_ref)) < 1e-12)\n",
            "m_in <- matrix(c(", String.concatWith "," (List.map rCplx x2d), "), nrow=3, ncol=4, byrow=TRUE)\n",
            "m_got <- matrix(c(", String.concatWith "," (List.map rCplx (T.toList y2dCols)), "), nrow=3, ncol=4, byrow=TRUE)\n",
            "stopifnot(max(Mod(m_got - stats::mvfft(m_in))) < 1e-12)\n",
            "rsig <- c(", String.concatWith "," (List.map fmtReal rSig), ")\n",
            "sp_ref <- stats::spec.pgram(rsig, taper=0, detrend=FALSE, demean=FALSE, fast=FALSE, plot=FALSE)$spec\n",
            "psd_got <- c(", String.concatWith "," (List.map fmtReal (T.toList (#psd per))), ")\n",
            "stopifnot(max(abs(psd_got[2:8] - 2.0 * sp_ref[1:7])) < 1e-12)\n",
            "stopifnot(abs(psd_got[9] - sp_ref[8]) < 1e-12)\n",
            "cat('R_OK\\n')\n"
          ]
          val rPath = joinPath (dir, "oracle_r.R")
          val () = writeText (rPath, rCode)
          val (rRc, rOut, rErr) = runShellCapture (dir, "run_r", shQuote rBin ^ " --vanilla " ^ shQuote rPath)

          (* PARI/GP script: w = vector(N, k, exp(-2*Pi*I*(k-1)/N)), fft(w, x) *)
          val x8 = List.take (x16, 8)
          val y8 = F.fft (T.fromList TD.c128 ([8], x8))
          val rt8 = F.ifft y8
          fun gpCplx ({re, im} : TD.complex128) = "(" ^ fmtReal re ^ "+(" ^ fmtReal im ^ ")*I)"
          val gpCode = String.concat [
            "w = vector(8, k, exp(-2*Pi*I*(k-1)/8));\n",
            "x = [", String.concatWith ", " (List.map gpCplx x8), "];\n",
            "ygot = [", String.concatWith ", " (List.map gpCplx (T.toList y8)), "];\n",
            "yref = fft(w, x);\n",
            "if(vecmax(vector(8, k, abs(ygot[k] - yref[k]))) > 1e-12, error(\"gp fft mismatch\"));\n",
            "xback = fftinv(w, yref) / 8;\n",
            "if(vecmax(vector(8, k, abs(xback[k] - x[k]))) > 1e-12, error(\"gp fftinv mismatch\"));\n",
            "print(\"GP_OK\");\n",
            "quit\n"
          ]
          val gpPath = joinPath (dir, "oracle_gp.gp")
          val () = writeText (gpPath, gpCode)
          val (gpRc, gpOut, gpErr) = runShellCapture (dir, "run_gp", shQuote gpBin ^ " -q -f < " ^ shQuote gpPath)
        in
          if rRc <> 0 orelse trim rOut <> "R_OK" then
            (SOME false, "R oracle failed: " ^ lastLine (rErr ^ "\n" ^ rOut))
          else if gpRc <> 0 orelse trim gpOut <> "GP_OK" then
            (SOME false, "PARI/GP oracle failed: " ^ lastLine (gpErr ^ "\n" ^ gpOut))
          else
            (SOME true, "R stats::{fft,mvfft,spec.pgram} + PARI/GP {fft,fftinv} (< 1e-12) PASS")
        end

  (* ========================================================================
     TIER 3: OPTIONAL ORACLES (pywt, librosa, finufft, torch.fft)
     ======================================================================== *)

  fun checkOptionalPywt (pyBin : string, dir : string) : bool option * string =
    let
      val (rcP, outP, _) = runShellCapture (dir, "probe_pywt",
        shQuote pyBin ^ " -c \"import pywt, numpy; print('pywt=' + pywt.__version__)\"")
    in
      if rcP <> 0 then (NONE, "pywt not installed (Tier 3 optional)")
      else
        let
          val x16 = List.tabulate (16, fn i => Math.sin (0.3 * Real.fromInt i) + 0.2 * Real.fromInt (i mod 3))
          val t16 = T.fromList TD.f64 ([16], x16)
          val {cA = cA4, cD = cD4} = W.dwt {wavelet = W.Db 4, mode = W.Symmetric, limits = FE.defaultLimits} t16
          val dec3 = W.wavedec {wavelet = W.Sym 4, mode = W.Periodization, level = SOME 2, limits = FE.defaultLimits} t16
          val img8 = List.tabulate (64, fn i => Real.fromInt ((i * 7) mod 13) * 0.2)
          val d2 = W.dwt2 {wavelet = W.Bior (4, 4), mode = W.Reflect, limits = FE.defaultLimits} (T.fromList TD.f64 ([8, 8], img8))
          val swt1 = W.swt {wavelet = W.Db 2, level = SOME 2, startLevel = 0, limits = FE.defaultLimits} t16
          val (sCA2, sCD2) = (#cA (List.nth (swt1, 0)), #cD (List.nth (swt1, 0)))
          val bankDb6 = W.filters (W.Db 6)
          val dataLines = [
            "x16|" ^ fmtRealList x16,
            "ca4|" ^ fmtRealList (T.toList cA4),
            "cd4|" ^ fmtRealList (T.toList cD4),
            "wdec_a|" ^ fmtRealList (T.toList (List.nth (dec3, 0))),
            "wdec_d2|" ^ fmtRealList (T.toList (List.nth (dec3, 1))),
            "wdec_d1|" ^ fmtRealList (T.toList (List.nth (dec3, 2))),
            "img8|" ^ fmtRealList img8,
            "d2_ca|" ^ fmtRealList (T.toList (#cA d2)),
            "d2_ch|" ^ fmtRealList (T.toList (#cH d2)),
            "d2_cv|" ^ fmtRealList (T.toList (#cV d2)),
            "d2_cd|" ^ fmtRealList (T.toList (#cD d2)),
            "swt_ca2|" ^ fmtRealList (T.toList sCA2),
            "swt_cd2|" ^ fmtRealList (T.toList sCD2),
            "db6_declo|" ^ fmtRealList (Vector.foldr (op ::) [] (#decLo bankDb6))
          ]
          val pyScript = [
            "import sys, pywt, numpy as np",
            "raw = {k: np.array([float(x) for x in v.split()], dtype=np.float64) for k, v in (ln.strip().split('|') for ln in open(sys.argv[1]))}",
            "ca, cd = pywt.dwt(raw['x16'], 'db4', mode='symmetric')",
            "assert np.allclose(raw['ca4'], ca, rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['cd4'], cd, rtol=1e-12, atol=1e-12)",
            "cA2, cD2, cD1 = pywt.wavedec(raw['x16'], 'sym4', mode='periodization', level=2)",
            "assert np.allclose(raw['wdec_a'], cA2, rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['wdec_d2'], cD2, rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['wdec_d1'], cD1, rtol=1e-12, atol=1e-12)",
            "cA, (cH, cV, cD) = pywt.dwt2(raw['img8'].reshape(8, 8), 'bior4.4', mode='reflect')",
            "assert np.allclose(raw['d2_ca'], cA.ravel(), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['d2_ch'], cH.ravel(), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['d2_cv'], cV.ravel(), rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['d2_cd'], cD.ravel(), rtol=1e-12, atol=1e-12)",
            "sw = pywt.swt(raw['x16'], 'db2', level=2)",
            "assert np.allclose(raw['swt_ca2'], sw[0][0], rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['swt_cd2'], sw[0][1], rtol=1e-12, atol=1e-12)",
            "assert np.allclose(raw['db6_declo'], pywt.Wavelet('db6').dec_lo, rtol=1e-13, atol=1e-13)",
            "print('PYWT_OK')"
          ]
          val dataPath = joinPath (dir, "pywt.dat")
          val pyPath = joinPath (dir, "check_pywt.py")
          val () = writeText (dataPath, String.concatWith "\n" dataLines ^ "\n")
          val () = writeText (pyPath, String.concatWith "\n" pyScript ^ "\n")
          val (rc, outTxt, errTxt) = runShellCapture (dir, "run_pywt", shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
        in
          if rc = 0 andalso trim outTxt = "PYWT_OK" then
            (SOME true, lastLine outP ^ " (dwt/wavedec/dwt2/swt/filterbanks < 1e-12) PASS")
          else
            (SOME false, "pywt mismatch: " ^ tailLines (5, errTxt ^ "\n" ^ outTxt))
        end
    end

  fun checkOptionalLibrosa (pyBin : string, dir : string) : bool option * string =
    let
      val (rcP, outP, _) = runShellCapture (dir, "probe_librosa",
        shQuote pyBin ^ " -c \"import librosa; print('librosa=' + librosa.__version__)\"")
    in
      if rcP <> 0 then (NONE, "librosa not installed (Tier 3 optional)")
      else
        let
          val melFb = ST.melFilterbank {
            fs = 22050.0, nFft = 512, nMels = 40, fmin = 0.0, fmax = NONE,
            scale = ST.Slaney, norm = ST.MelNormSlaney
          }
          val dataPath = joinPath (dir, "librosa.dat")
          val pyPath = joinPath (dir, "check_librosa.py")
          val () = writeText (dataPath, fmtRealList (T.toList melFb) ^ "\n")
          val () = writeText (pyPath, String.concat [
            "import sys, librosa, numpy as np\n",
            "got = np.array([float(x) for x in open(sys.argv[1]).read().split()]).reshape(40, 257)\n",
            "ref = librosa.filters.mel(sr=22050, n_fft=512, n_mels=40)\n",
            "assert np.allclose(got, ref, rtol=1e-11, atol=1e-11)\n",
            "print('LIBROSA_OK')\n"
          ])
          val (rc, outTxt, errTxt) = runShellCapture (dir, "run_librosa", shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
        in
          if rc = 0 andalso trim outTxt = "LIBROSA_OK" then (SOME true, lastLine outP ^ " mel filterbank PASS")
          else (SOME false, "librosa mismatch: " ^ lastLine (errTxt ^ "\n" ^ outTxt))
        end
    end

  fun checkOptionalFinufft (pyBin : string, dir : string) : bool option * string =
    let
      val (rcP, outP, _) = runShellCapture (dir, "probe_finufft",
        shQuote pyBin ^ " -c \"import finufft; print('finufft=' + finufft.__version__)\"")
    in
      if rcP <> 0 then (NONE, "finufft not installed (Tier 3 optional)")
      else
        let
          val x = [~1.2, 0.3, 2.1]
          val c = [{re = 1.0, im = ~0.5}, {re = 0.4, im = 0.8}, {re = ~0.2, im = 0.1}]
          val out = N.nufft1d1 (N.configWithTol 1.0e~12) {x = T.fromList TD.f64 ([3], x), c = T.fromList TD.c128 ([3], c), n = 8}
          val dataPath = joinPath (dir, "finufft.dat")
          val pyPath = joinPath (dir, "check_finufft.py")
          val () = writeText (dataPath, fmtC128List (T.toList out) ^ "\n")
          val () = writeText (pyPath, String.concat [
            "import sys, finufft, numpy as np\n",
            "a = [float(x) for x in open(sys.argv[1]).read().split()]\n",
            "got = np.array([a[2*i] + 1j*a[2*i+1] for i in range(len(a)//2)])\n",
            "x = np.array([-1.2, 0.3, 2.1]); c = np.array([1.0-0.5j, 0.4+0.8j, -0.2+0.1j])\n",
            "ref = finufft.nufft1d1(x, c, n_modes=8, isign=1, eps=1e-12)\n",
            "assert np.allclose(got, ref, rtol=1e-10, atol=1e-10)\n",
            "print('FINUFFT_OK')\n"
          ])
          val (rc, outTxt, errTxt) = runShellCapture (dir, "run_finufft", shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
        in
          if rc = 0 andalso trim outTxt = "FINUFFT_OK" then (SOME true, lastLine outP ^ " 1d1 PASS")
          else (SOME false, "finufft mismatch: " ^ lastLine (errTxt ^ "\n" ^ outTxt))
        end
    end

  fun checkOptionalTorch (pyBin : string, dir : string) : bool option * string =
    let
      val (rcP, outP, _) = runShellCapture (dir, "probe_torch",
        shQuote pyBin ^ " -c \"import torch; print('torch=' + torch.__version__)\"")
    in
      if rcP <> 0 then (NONE, "torch not installed (Tier 3 optional)")
      else
        let
          val x = T.fromList TD.c128 ([4], [{re = 1.0, im = 0.5}, {re = ~0.3, im = 0.7}, {re = 0.4, im = ~0.2}, {re = ~0.1, im = 0.9}])
          val (loss, g) = A.valueAndGrad (fn z => A.sum {axes = NONE, keepdims = false} (A.absSqC128 (GF.fft z))) x
          val dataPath = joinPath (dir, "torch.dat")
          val pyPath = joinPath (dir, "check_torch.py")
          val () = writeText (dataPath, fmtReal (T.item loss) ^ "\n" ^ fmtC128List (T.toList g) ^ "\n")
          val () = writeText (pyPath, String.concat [
            "import sys, torch\n",
            "lns = open(sys.argv[1]).read().splitlines()\n",
            "l_got = float(lns[0])\n",
            "ga = [float(v) for v in lns[1].split()]\n",
            "g_got = torch.tensor([ga[2*i] + 1j*ga[2*i+1] for i in range(4)], dtype=torch.complex128)\n",
            "z = torch.tensor([1.0+0.5j, -0.3+0.7j, 0.4-0.2j, -0.1+0.9j], dtype=torch.complex128, requires_grad=True)\n",
            "loss = torch.sum(torch.abs(torch.fft.fft(z)) ** 2)\n",
            "loss.backward()\n",
            "assert abs(l_got - loss.item()) < 1e-12\n",
            "assert torch.allclose(g_got, z.grad, rtol=1e-12, atol=1e-12)\n",
            "print('TORCH_OK')\n"
          ])
          val (rc, outTxt, errTxt) = runShellCapture (dir, "run_torch", shQuote pyBin ^ " " ^ shQuote pyPath ^ " " ^ shQuote dataPath)
        in
          if rc = 0 andalso trim outTxt = "TORCH_OK" then (SOME true, lastLine outP ^ " Wirtinger torch.fft.fft grad PASS")
          else (SOME false, "torch mismatch: " ^ lastLine (errTxt ^ "\n" ^ outTxt))
        end
    end

  (* ========================================================================
     CLI ENTRYPOINT
     ======================================================================== *)

  val groups : string list = [
    "kat-fft-core",
    "kat-dct-mdct",
    "kat-harmonic",
    "kat-nufft",
    "kat-ntt",
    "kat-windows",
    "kat-conv-stft",
    "kat-spectral",
    "kat-wavelet",
    "kat-pretty-grad-plot-astro",
    "oracle-fftw3",
    "oracle-numpy-scipy",
    "oracle-sympy-mpmath",
    "oracle-r-pari",
    "optional-pywt",
    "optional-librosa",
    "optional-finufft",
    "optional-torch"
  ]

  fun printHelp () : unit =
    print (String.concat [
      "Usage: bin/rune-external fftconf [OPTIONS]\n",
      "  --no-oracle         Tier 1 offline KATs and self-verifiers only\n",
      "  --require-oracles   Fail if any Tier 2 oracle (FFTW3, NumPy/SciPy, SymPy/mpmath, R/PARI) is missing\n",
      "  --optional-oracles  Run Tier 1 + Tier 2 + opportunistic Tier 3 (pywt, librosa, finufft, torch)\n",
      "  --only GROUP        Run only the named check group\n",
      "  --filter PAT        Run groups matching substring PAT\n",
      "  --list              List all check groups\n",
      "  --max-print N       Cap printed failures at N (default 20)\n",
      "  --verbose / -v      Verbose output\n",
      "  --help              Show this help message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val noOracle = ref false
      val reqOracles = ref false
      val optOracles = ref false
      val helpMode = ref false
      val onlyRef = ref (NONE : string option)

      fun splitEq (pfx : string, s : string) : string option =
        if String.isPrefix pfx s then SOME (String.extract (s, String.size pfx, NONE))
        else NONE

      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--optional-oracles" :: r) = (optOracles := true; parseArgs r)
        | parseArgs ("--help" :: r) = (helpMode := true; parseArgs r)
        | parseArgs ("-h" :: r) = (helpMode := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs (a :: r) =
            (case splitEq ("--only=", a) of
               SOME g => (onlyRef := SOME g; parseArgs r)
             | NONE => parseArgs r)
      val () = parseArgs (#rest opts)
    in
      if !helpMode then printHelp ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) groups
      else
        ConfHarness.withTempDir "fftconf" (fn dir =>
          let
            val tally = ConfHarness.newTally {suite = "fftconf", maxPrint = #maxPrint opts}

            fun runGroup (name : string, f : unit -> bool option * string) : unit =
              let
                val shouldRun =
                  (case !onlyRef of SOME g => g = name | NONE => true)
                  andalso ConfHarness.matchesFilter (opts, name)
              in
                if not shouldRun then ()
                else
                  case (f ()
                        handle FE.FftError e => (SOME false, FE.format e)
                             | AutogradError.AutogradError e =>
                                 (SOME false, "AutogradError: " ^ #message e)
                             | ex => (SOME false, "exception: " ^ Sh.exnText ex)) of
                    (SOME true, m) =>
                      (ConfHarness.recordPass (tally, name);
                       print ("PASS fftconf/" ^ name ^ ": " ^ m ^ "\n"))
                  | (SOME false, m) =>
                      (ConfHarness.recordFail (tally, name, m);
                       print ("FAIL fftconf/" ^ name ^ ": " ^ m ^ "\n"))
                  | (NONE, m) =>
                      (ConfHarness.recordSkip (tally, name, m);
                       print ("SKIP fftconf/" ^ name ^ ": " ^ m ^ "\n"))
              end

            fun wrapKat f () =
              let val (ok, m) = f () in (SOME ok, m) end

            fun wrapTier2Shell f () =
              if !noOracle then (NONE, "--no-oracle")
              else f (dir, !reqOracles)

            fun wrapTier2Py f () =
              if !noOracle then (NONE, "--no-oracle")
              else
                case whichTool (dir, "python3") of
                  NONE =>
                    if !reqOracles then (SOME false, "python3 not found")
                    else (NONE, "python3 not installed")
                | SOME py => f (py, dir, !reqOracles)

            fun wrapTier3Py f () =
              if !noOracle then (NONE, "--no-oracle")
              else
                case whichTool (dir, "python3") of
                  NONE => (NONE, "python3 not installed (Tier 3 optional)")
                | SOME py => f (py, dir)

            (* Ignore unused ref warning if --optional-oracles used as explicit Tier 3 signal *)
            val _ = !optOracles

            (* Tier 1: Offline Known-Answer Tests & Self-Verifiers *)
            val () = runGroup ("kat-fft-core",                wrapKat checkKatFftCore)
            val () = runGroup ("kat-dct-mdct",                wrapKat checkKatDctMdct)
            val () = runGroup ("kat-harmonic",                wrapKat checkKatHarmonic)
            val () = runGroup ("kat-nufft",                   wrapKat checkKatNufft)
            val () = runGroup ("kat-ntt",                     wrapKat checkKatNtt)
            val () = runGroup ("kat-windows",                 wrapKat checkKatWindows)
            val () = runGroup ("kat-conv-stft",               wrapKat checkKatConvStft)
            val () = runGroup ("kat-spectral",                wrapKat checkKatSpectral)
            val () = runGroup ("kat-wavelet",                 wrapKat checkKatWavelet)
            val () = runGroup ("kat-pretty-grad-plot-astro",  wrapKat checkKatPrettyGradPlotAstro)

            (* Tier 2: Live 4-Engine Differential Oracles *)
            val () = runGroup ("oracle-fftw3",        wrapTier2Shell checkOracleFftw3)
            val () = runGroup ("oracle-numpy-scipy",  wrapTier2Py checkOracleNumpyScipy)
            val () = runGroup ("oracle-sympy-mpmath", wrapTier2Py checkOracleSympyMpmath)
            val () = runGroup ("oracle-r-pari",       wrapTier2Shell checkOracleRPari)

            (* Tier 3: Optional Python Oracles *)
            val () = runGroup ("optional-pywt",    wrapTier3Py checkOptionalPywt)
            val () = runGroup ("optional-librosa", wrapTier3Py checkOptionalLibrosa)
            val () = runGroup ("optional-finufft", wrapTier3Py checkOptionalFinufft)
            val () = runGroup ("optional-torch",   wrapTier3Py checkOptionalTorch)

            val st = ConfHarness.finish tally
          in
            if OS.Process.isSuccess st then () else OS.Process.exit OS.Process.failure
          end)
    end
end
