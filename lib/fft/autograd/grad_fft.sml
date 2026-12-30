(* Differentiable Fourier, trigonometric, STFT, Mel, FFT convolution, and
   wavelet primitives over native complex and real `lib/autograd` variables.

   Implements: GRAD_FFT *)
structure GradFft :> GRAD_FFT =
struct
  structure A = Autograd
  structure D = TensorDtype

  type log_mel_opts = {
    mel : Stft.mel_spectrogram_opts,
    refVal : real,
    amin : real,
    topDb : real option
  }

  val defaultLogMelOpts : log_mel_opts = {
    mel = Stft.defaultMelSpectrogramOpts,
    refVal = 1.0,
    amin = 1.0e~10,
    topDb = SOME 80.0
  }

  (* ---- Small Helpers ---- *)

  fun swapNorm (nm : FftPlan.norm) : FftPlan.norm =
    case nm of
      FftPlan.Backward => FftPlan.Forward
    | FftPlan.Forward => FftPlan.Backward
    | FftPlan.Ortho => FftPlan.Ortho
    | FftPlan.Unnormalized => FftPlan.Unnormalized

  fun normalizeAxis (ctx : string, rk : int, ax : int) : int =
    if rk = 0 then
      FftError.fail (FftError.InvalidShape, ctx,
        "cannot transform a 0-D scalar tensor")
    else
      let
        val a = if ax < 0 then rk + ax else ax
      in
        if a < 0 orelse a >= rk then
          FftError.fail (FftError.InvalidAxis, ctx,
            "axis " ^ Int.toString ax ^ " is out of bounds for rank " ^ Int.toString rk)
        else a
      end

  fun normalizeAxesList (ctx : string, rk : int, axes : int list) : int list =
    let
      val seen = Array.array (rk, false)
      fun step ax =
        let
          val a = if ax < 0 then rk + ax else ax
        in
          if a < 0 orelse a >= rk then
            FftError.fail (FftError.InvalidAxis, ctx,
              "axis " ^ Int.toString ax ^ " is out of bounds for rank " ^ Int.toString rk)
          else if Array.sub (seen, a) then
            FftError.fail (FftError.InvalidAxis, ctx,
              "duplicate axis " ^ Int.toString ax ^ " in axis list")
          else (Array.update (seen, a, true); a)
        end
    in
      List.map step axes
    end

  fun resolveNdSpecs (ctx : string, rk : int, sOpt : int list option, axesOpt : int list option)
      : (int * int option) list =
    case (sOpt, axesOpt) of
      (NONE, NONE) => List.tabulate (rk, fn i => (i, NONE))
    | (SOME sList, NONE) =>
        let
          val k = List.length sList
        in
          if k > rk then
            FftError.fail (FftError.InvalidShape, ctx,
              "shape list s of length " ^ Int.toString k
              ^ " exceeds tensor rank " ^ Int.toString rk)
          else
            let
              val startAx = rk - k
              val axList = List.tabulate (k, fn i => startAx + i)
            in
              ListPair.zip (axList, List.map SOME sList)
            end
        end
    | (NONE, SOME axList) =>
        List.map (fn a => (a, NONE)) (normalizeAxesList (ctx, rk, axList))
    | (SOME sList, SOME axList) =>
        if List.length sList <> List.length axList then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "s (length " ^ Int.toString (List.length sList)
            ^ ") and axes (length " ^ Int.toString (List.length axList) ^ ") must have equal length")
        else
          ListPair.zip (normalizeAxesList (ctx, rk, axList), List.map SOME sList)

  fun replaceAt (xs : 'a list, idx : int, v : 'a) : 'a list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (y :: ys, i, acc) = lp (ys, i + 1, (if i = idx then v else y) :: acc)
    in
      lp (xs, 0, [])
    end

  fun zeroOf (dt : 'a D.dtype) : 'a = Tensor.item (Tensor.zeros dt [1])

  fun padOrTruncateAxisTensor (x : 'a Tensor.t, ax : int, targetLen : int) : 'a Tensor.t =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val curLen = List.nth (shp, ax)
    in
      if curLen = targetLen then x
      else if curLen > targetLen then
        let
          val items = List.tabulate (rk, fn i =>
            if i = ax then Tensor.Range {start = SOME 0, stop = SOME targetLen, step = NONE}
            else Tensor.All)
        in
          Tensor.slice (x, items)
        end
      else
        let
          val widths = List.tabulate (rk, fn i =>
            if i = ax then (0, targetLen - curLen) else (0, 0))
        in
          Tensor.padConstant {widths = widths, value = zeroOf (Tensor.dtype x)} x
        end
    end

  fun padOrTruncateAxisVar (v : 'a A.var, ax : int, targetLen : int) : 'a A.var =
    let
      val shp = A.shape v
      val rk = List.length shp
      val curLen = List.nth (shp, ax)
    in
      if curLen = targetLen then v
      else if curLen > targetLen then
        let
          val items = List.tabulate (rk, fn i =>
            if i = ax then Tensor.Range {start = SOME 0, stop = SOME targetLen, step = NONE}
            else Tensor.All)
        in
          A.slice (v, items)
        end
      else
        let
          val widths = List.tabulate (rk, fn i =>
            if i = ax then (0, targetLen - curLen) else (0, 0))
        in
          A.padConstant {widths = widths, value = zeroOf (A.dtype v)} v
        end
    end

  fun axisWeightTensor (dt : 'a D.dtype, rk : int, ax : int, wVec : RealVector.vector) : 'a Tensor.t =
    let
      val len = RealVector.length wVec
      val w1d = Tensor.cast dt (Tensor.fromRealVector ([len], wVec))
      val bcastShp = List.tabulate (rk, fn i => if i = ax then len else 1)
    in
      Tensor.reshape (w1d, bcastShp)
    end

  fun rfftWeightVec (n : int, len : int, interiorWeight : real) : RealVector.vector =
    RealVector.tabulate (len, fn k =>
      if k = 0 orelse (n mod 2 = 0 andalso k = n div 2) then 1.0
      else interiorWeight)

  fun badArity (ctx : string) : 'a =
    FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch")

  (* ---- Complex-to-Complex Differentiable FFTs (`C128` and `C64`) ---- *)

  fun fftOpts (opts : Fft.opts1d) (x : A.c128) : A.c128 =
    let
      val ctx = "GradFft.fftOpts"
      val px0 = A.primal x
      val shp0 = Tensor.shape px0
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.fftOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisTensor (Fft.ifftOpts adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = fftOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisVar (ifftOpts adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and ifftOpts (opts : Fft.opts1d) (x : A.c128) : A.c128 =
    let
      val ctx = "GradFft.ifftOpts"
      val px0 = A.primal x
      val shp0 = Tensor.shape px0
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.ifftOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisTensor (Fft.fftOpts adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = ifftOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisVar (fftOpts adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun fft x = fftOpts Fft.defaultOpts1d x
  fun ifft x = ifftOpts Fft.defaultOpts1d x

  fun fftnSteps (ctx : string, shp : int list, opts : Fft.optsNd) : (int * int) list =
    let
      val rk = List.length shp
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
      fun collect ([], _, acc) = List.rev acc
        | collect ((ax, nOpt) :: rest, curShp, acc) =
            let
              val inLen = List.nth (curShp, ax)
              val n = case nOpt of SOME v => v | NONE => inLen
              val nextShp = replaceAt (curShp, ax, n)
            in
              collect (rest, nextShp, (ax, inLen) :: acc)
            end
    in
      collect (specs, shp, [])
    end

  fun fftn (opts : Fft.optsNd) (x : A.c128) : A.c128 =
    let
      val ctx = "GradFft.fftn"
      val shp0 = A.shape x
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.fftn opts px
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisTensor (
                   Fft.ifftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = fftn opts vx
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisVar (
                   ifftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  and ifftn (opts : Fft.optsNd) (x : A.c128) : A.c128 =
    let
      val ctx = "GradFft.ifftn"
      val shp0 = A.shape x
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.ifftn opts px
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisTensor (
                   Fft.fftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = ifftn opts vx
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisVar (
                   fftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun fft2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.fft2",
        "fft2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else fftn {s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun ifft2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.ifft2",
        "ifft2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else ifftn {s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun fftOptsC64 (opts : Fft.opts1d) (x : A.c64) : A.c64 =
    let
      val ctx = "GradFft.fftOptsC64"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.fftOptsC64 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisTensor (Fft.ifftOptsC64 adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = fftOptsC64 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisVar (ifftOptsC64 adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and ifftOptsC64 (opts : Fft.opts1d) (x : A.c64) : A.c64 =
    let
      val ctx = "GradFft.ifftOptsC64"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.ifftOptsC64 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisTensor (Fft.fftOptsC64 adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = ifftOptsC64 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g => [padOrTruncateAxisVar (fftOptsC64 adjOpts g, ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun fftC64 x = fftOptsC64 Fft.defaultOpts1d x
  fun ifftC64 x = ifftOptsC64 Fft.defaultOpts1d x

  fun fftnC64 (opts : Fft.optsNd) (x : A.c64) : A.c64 =
    let
      val ctx = "GradFft.fftnC64"
      val shp0 = A.shape x
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.fftnC64 opts px
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisTensor (
                   Fft.ifftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = fftnC64 opts vx
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisVar (
                   ifftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  and ifftnC64 (opts : Fft.optsNd) (x : A.c64) : A.c64 =
    let
      val ctx = "GradFft.ifftnC64"
      val shp0 = A.shape x
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.ifftnC64 opts px
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisTensor (
                   Fft.fftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = ifftnC64 opts vx
            val steps = List.rev (fftnSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen), acc) =>
                 padOrTruncateAxisVar (
                   fftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                   ax, inLen)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  (* ---- Real-to-Complex & Complex-to-Real Differentiable FFTs ---- *)

  fun rfftOpts (opts : Fft.opts1d) (x : A.f64) : A.c128 =
    let
      val ctx = "GradFft.rfftOpts"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.rfftOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 0.5))
            val adjOpts = {n = SOME n, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisTensor (Fft.irfftOpts adjOpts (Tensor.mul (g, w)), ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = rfftOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 0.5)))
            val adjOpts = {n = SOME n, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisVar (irfftOpts adjOpts (A.mul (g, w)), ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and irfftOpts (opts : Fft.opts1d) (z : A.c128) : A.f64 =
    let
      val ctx = "GradFft.irfftOpts"
      val shp0 = A.shape z
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Fft.irfftOpts opts pz
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 2.0))
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisTensor (Tensor.mul (Fft.rfftOpts adjOpts g, w), ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vz] =>
          let
            val y = irfftOpts opts vz
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 2.0)))
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisVar (A.mul (rfftOpts adjOpts g, w), ax, inLen)])
          end
          | _ => badArity ctx)
      } [z]
    end

  fun rfft x = rfftOpts Fft.defaultOpts1d x
  fun irfft nOpt z =
    irfftOpts {n = nOpt, axis = ~1, norm = FftPlan.Backward, limits = FftError.defaultLimits} z

  fun rfftn (opts : Fft.optsNd) (x : A.f64) : A.c128 =
    let
      val ctx = "GradFft.rfftn"
      val shp0 = A.shape x
      val rk = List.length shp0
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
      fun computePlan () =
        let
          val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
        in
          case List.rev specs of
            [] => NONE
          | (lastAx, lastNOpt) :: revInit =>
              let
                val lastInLen = List.nth (shp0, lastAx)
                val lastN = case lastNOpt of SOME v => v | NONE => lastInLen
                val lastK = lastN div 2 + 1
                val shp1 = replaceAt (shp0, lastAx, lastK)
                val initSpecs = List.rev revInit
                fun collect ([], _, acc) = List.rev acc
                  | collect ((ax, nOpt) :: rest, curShp, acc) =
                      let
                        val inLen = List.nth (curShp, ax)
                        val n = case nOpt of SOME v => v | NONE => inLen
                      in
                        collect (rest, replaceAt (curShp, ax, n), (ax, inLen) :: acc)
                      end
              in
                SOME ((lastAx, lastInLen, lastN, lastK), List.rev (collect (initSpecs, shp1, [])))
              end
        end
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.rfftn opts px
          in
            (y, fn g =>
              case computePlan () of
                NONE => [Tensor.realPartC128 g]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val g1 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisTensor (
                          Fft.ifftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g revInitSteps
                    val w = axisWeightTensor (D.c128, rk, lastAx, rfftWeightVec (lastN, lastK, 0.5))
                    val g2 = Fft.irfftOpts {n = SOME lastN, axis = lastAx, norm = adjNorm, limits = lim}
                               (Tensor.mul (g1, w))
                  in
                    [padOrTruncateAxisTensor (g2, lastAx, lastInLen)]
                  end)
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = rfftn opts vx
          in
            (y, fn g =>
              case computePlan () of
                NONE => [A.realPartC128 g]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val g1 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisVar (
                          ifftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g revInitSteps
                    val w = A.const (axisWeightTensor (D.c128, rk, lastAx, rfftWeightVec (lastN, lastK, 0.5)))
                    val g2 = irfftOpts {n = SOME lastN, axis = lastAx, norm = adjNorm, limits = lim}
                               (A.mul (g1, w))
                  in
                    [padOrTruncateAxisVar (g2, lastAx, lastInLen)]
                  end)
          end
          | _ => badArity ctx)
      } [x]
    end

  and irfftn (opts : Fft.optsNd) (z : A.c128) : A.f64 =
    let
      val ctx = "GradFft.irfftn"
      val shp0 = A.shape z
      val rk = List.length shp0
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
      fun computePlan () =
        let
          val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
        in
          case List.rev specs of
            [] => NONE
          | (lastAx, lastNOpt) :: revInit =>
              let
                val initSpecs = List.rev revInit
                fun collect ([], curShp, acc) = (curShp, List.rev acc)
                  | collect ((ax, nOpt) :: rest, curShp, acc) =
                      let
                        val inLen = List.nth (curShp, ax)
                        val n = case nOpt of SOME v => v | NONE => inLen
                      in
                        collect (rest, replaceAt (curShp, ax, n), (ax, inLen) :: acc)
                      end
                val (shpBeforeLast, initSteps) = collect (initSpecs, shp0, [])
                val lastInLen = List.nth (shpBeforeLast, lastAx)
                val lastN = case lastNOpt of SOME v => v | NONE => 2 * (lastInLen - 1)
                val lastK = lastN div 2 + 1
              in
                SOME ((lastAx, lastInLen, lastN, lastK), List.rev initSteps)
              end
        end
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Fft.irfftn opts pz
          in
            (y, fn g =>
              case computePlan () of
                NONE => [Tensor.makeComplex128 (g, Tensor.zerosLike g)]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val w = axisWeightTensor (D.c128, rk, lastAx, rfftWeightVec (lastN, lastK, 2.0))
                    val g1 = Tensor.mul (
                      Fft.rfftOpts {n = NONE, axis = lastAx, norm = adjNorm, limits = lim} g, w)
                    val g2 = padOrTruncateAxisTensor (g1, lastAx, lastInLen)
                    val g3 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisTensor (
                          Fft.fftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g2 revInitSteps
                  in
                    [g3]
                  end)
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vz] =>
          let
            val y = irfftn opts vz
          in
            (y, fn g =>
              case computePlan () of
                NONE => [A.makeComplex128 (g, A.const (Tensor.zerosLike (A.primal g)))]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val w = A.const (axisWeightTensor (D.c128, rk, lastAx, rfftWeightVec (lastN, lastK, 2.0)))
                    val g1 = A.mul (
                      rfftOpts {n = NONE, axis = lastAx, norm = adjNorm, limits = lim} g, w)
                    val g2 = padOrTruncateAxisVar (g1, lastAx, lastInLen)
                    val g3 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisVar (
                          fftOpts {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g2 revInitSteps
                  in
                    [g3]
                  end)
          end
          | _ => badArity ctx)
      } [z]
    end

  fun rfft2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.rfft2",
        "rfft2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else rfftn {s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun irfft2 sOpt z =
    if A.rank z < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.irfft2",
        "irfft2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank z))
    else
      let
        val sL = case sOpt of NONE => NONE | SOME (s0, s1) => SOME [s0, s1]
      in
        irfftn {s = sL, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} z
      end

  fun rfftOptsF32 (opts : Fft.opts1d) (x : A.f32) : A.c64 =
    let
      val ctx = "GradFft.rfftOptsF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.rfftOptsF32 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 0.5))
            val adjOpts = {n = SOME n, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisTensor (Fft.irfftOptsF32 adjOpts (Tensor.mul (g, w)), ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = rfftOptsF32 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 0.5)))
            val adjOpts = {n = SOME n, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisVar (irfftOptsF32 adjOpts (A.mul (g, w)), ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and irfftOptsF32 (opts : Fft.opts1d) (z : A.c64) : A.f32 =
    let
      val ctx = "GradFft.irfftOptsF32"
      val shp0 = A.shape z
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Fft.irfftOptsF32 opts pz
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 2.0))
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisTensor (Tensor.mul (Fft.rfftOptsF32 adjOpts g, w), ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vz] =>
          let
            val y = irfftOptsF32 opts vz
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 2.0)))
            val adjOpts = {n = NONE, axis = ax, norm = swapNorm (#norm opts), limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisVar (A.mul (rfftOptsF32 adjOpts g, w), ax, inLen)])
          end
          | _ => badArity ctx)
      } [z]
    end

  fun rfftF32 x = rfftOptsF32 Fft.defaultOpts1d x
  fun irfftF32 nOpt z =
    irfftOptsF32 {n = nOpt, axis = ~1, norm = FftPlan.Backward, limits = FftError.defaultLimits} z

  fun rfftnF32 (opts : Fft.optsNd) (x : A.f32) : A.c64 =
    let
      val ctx = "GradFft.rfftnF32"
      val shp0 = A.shape x
      val rk = List.length shp0
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
      fun computePlan () =
        let
          val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
        in
          case List.rev specs of
            [] => NONE
          | (lastAx, lastNOpt) :: revInit =>
              let
                val lastInLen = List.nth (shp0, lastAx)
                val lastN = case lastNOpt of SOME v => v | NONE => lastInLen
                val lastK = lastN div 2 + 1
                val shp1 = replaceAt (shp0, lastAx, lastK)
                val initSpecs = List.rev revInit
                fun collect ([], _, acc) = List.rev acc
                  | collect ((ax, nOpt) :: rest, curShp, acc) =
                      let
                        val inLen = List.nth (curShp, ax)
                        val n = case nOpt of SOME v => v | NONE => inLen
                      in
                        collect (rest, replaceAt (curShp, ax, n), (ax, inLen) :: acc)
                      end
              in
                SOME ((lastAx, lastInLen, lastN, lastK), List.rev (collect (initSpecs, shp1, [])))
              end
        end
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.rfftnF32 opts px
          in
            (y, fn g =>
              case computePlan () of
                NONE => [Tensor.realPartC64 g]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val g1 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisTensor (
                          Fft.ifftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g revInitSteps
                    val w = axisWeightTensor (D.c64, rk, lastAx, rfftWeightVec (lastN, lastK, 0.5))
                    val g2 = Fft.irfftOptsF32 {n = SOME lastN, axis = lastAx, norm = adjNorm, limits = lim}
                               (Tensor.mul (g1, w))
                  in
                    [padOrTruncateAxisTensor (g2, lastAx, lastInLen)]
                  end)
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = rfftnF32 opts vx
          in
            (y, fn g =>
              case computePlan () of
                NONE => [A.realPartC64 g]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val g1 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisVar (
                          ifftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g revInitSteps
                    val w = A.const (axisWeightTensor (D.c64, rk, lastAx, rfftWeightVec (lastN, lastK, 0.5)))
                    val g2 = irfftOptsF32 {n = SOME lastN, axis = lastAx, norm = adjNorm, limits = lim}
                               (A.mul (g1, w))
                  in
                    [padOrTruncateAxisVar (g2, lastAx, lastInLen)]
                  end)
          end
          | _ => badArity ctx)
      } [x]
    end

  and irfftnF32 (opts : Fft.optsNd) (z : A.c64) : A.f32 =
    let
      val ctx = "GradFft.irfftnF32"
      val shp0 = A.shape z
      val rk = List.length shp0
      val adjNorm = swapNorm (#norm opts)
      val lim = #limits opts
      fun computePlan () =
        let
          val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
        in
          case List.rev specs of
            [] => NONE
          | (lastAx, lastNOpt) :: revInit =>
              let
                val initSpecs = List.rev revInit
                fun collect ([], curShp, acc) = (curShp, List.rev acc)
                  | collect ((ax, nOpt) :: rest, curShp, acc) =
                      let
                        val inLen = List.nth (curShp, ax)
                        val n = case nOpt of SOME v => v | NONE => inLen
                      in
                        collect (rest, replaceAt (curShp, ax, n), (ax, inLen) :: acc)
                      end
                val (shpBeforeLast, initSteps) = collect (initSpecs, shp0, [])
                val lastInLen = List.nth (shpBeforeLast, lastAx)
                val lastN = case lastNOpt of SOME v => v | NONE => 2 * (lastInLen - 1)
                val lastK = lastN div 2 + 1
              in
                SOME ((lastAx, lastInLen, lastN, lastK), List.rev initSteps)
              end
        end
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Fft.irfftnF32 opts pz
          in
            (y, fn g =>
              case computePlan () of
                NONE => [Tensor.makeComplex64 (g, Tensor.zerosLike g)]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val w = axisWeightTensor (D.c64, rk, lastAx, rfftWeightVec (lastN, lastK, 2.0))
                    val g1 = Tensor.mul (
                      Fft.rfftOptsF32 {n = NONE, axis = lastAx, norm = adjNorm, limits = lim} g, w)
                    val g2 = padOrTruncateAxisTensor (g1, lastAx, lastInLen)
                    val g3 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisTensor (
                          Fft.fftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g2 revInitSteps
                  in
                    [g3]
                  end)
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vz] =>
          let
            val y = irfftnF32 opts vz
          in
            (y, fn g =>
              case computePlan () of
                NONE => [A.makeComplex64 (g, A.const (Tensor.zerosLike (A.primal g)))]
              | SOME ((lastAx, lastInLen, lastN, lastK), revInitSteps) =>
                  let
                    val w = A.const (axisWeightTensor (D.c64, rk, lastAx, rfftWeightVec (lastN, lastK, 2.0)))
                    val g1 = A.mul (
                      rfftOptsF32 {n = NONE, axis = lastAx, norm = adjNorm, limits = lim} g, w)
                    val g2 = padOrTruncateAxisVar (g1, lastAx, lastInLen)
                    val g3 =
                      List.foldl (fn ((ax, inLen), acc) =>
                        padOrTruncateAxisVar (
                          fftOptsC64 {n = NONE, axis = ax, norm = adjNorm, limits = lim} acc,
                          ax, inLen)) g2 revInitSteps
                  in
                    [g3]
                  end)
          end
          | _ => badArity ctx)
      } [z]
    end

  (* ---- Hermitian-Symmetric Differentiable Transforms ---- *)

  fun hfft (opts : Fft.opts1d) (z : A.c128) : A.f64 =
    let
      val ctx = "GradFft.hfft"
      val shp0 = A.shape z
      val rk = List.length shp0
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Fft.hfft opts pz
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 2.0))
            val rOpts = {n = NONE, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [Tensor.conj (padOrTruncateAxisTensor (Tensor.mul (Fft.rfftOpts rOpts g, w), ax, inLen))])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vz] =>
          let
            val y = irfftOpts opts' (A.conj vz)
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 2.0)))
            val rOpts = {n = NONE, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [A.conj (padOrTruncateAxisVar (A.mul (rfftOpts rOpts g, w), ax, inLen))])
          end
          | _ => badArity ctx)
      } [z]
    end

  fun ihfft (opts : Fft.opts1d) (x : A.f64) : A.c128 =
    let
      val ctx = "GradFft.ihfft"
      val shp0 = A.shape x
      val rk = List.length shp0
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.ihfft opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 0.5))
            val irOpts = {n = SOME n, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisTensor (
                 Fft.irfftOpts irOpts (Tensor.mul (Tensor.conj g, w)), ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = A.conj (rfftOpts opts' vx)
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c128, rk, ax, rfftWeightVec (n, kLen, 0.5)))
            val irOpts = {n = SOME n, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisVar (
                 irfftOpts irOpts (A.mul (A.conj g, w)), ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun hfftC64 (opts : Fft.opts1d) (z : A.c64) : A.f32 =
    let
      val ctx = "GradFft.hfftC64"
      val shp0 = A.shape z
      val rk = List.length shp0
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Fft.hfftC64 opts pz
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 2.0))
            val rOpts = {n = NONE, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [Tensor.conj (padOrTruncateAxisTensor (Tensor.mul (Fft.rfftOptsF32 rOpts g, w), ax, inLen))])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vz] =>
          let
            val y = irfftOptsF32 opts' (A.conj vz)
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => 2 * (inLen - 1)
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 2.0)))
            val rOpts = {n = NONE, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [A.conj (padOrTruncateAxisVar (A.mul (rfftOptsF32 rOpts g, w), ax, inLen))])
          end
          | _ => badArity ctx)
      } [z]
    end

  fun ihfftF32 (opts : Fft.opts1d) (x : A.f32) : A.c64 =
    let
      val ctx = "GradFft.ihfftF32"
      val shp0 = A.shape x
      val rk = List.length shp0
      val opts' = {n = #n opts, axis = #axis opts, norm = swapNorm (#norm opts), limits = #limits opts}
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Fft.ihfftF32 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 0.5))
            val irOpts = {n = SOME n, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisTensor (
                 Fft.irfftOptsF32 irOpts (Tensor.mul (Tensor.conj g, w)), ax, inLen)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = A.conj (rfftOptsF32 opts' vx)
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
            val kLen = n div 2 + 1
            val w = A.const (axisWeightTensor (D.c64, rk, ax, rfftWeightVec (n, kLen, 0.5)))
            val irOpts = {n = SOME n, axis = ax, norm = #norm opts, limits = #limits opts}
          in
            (y, fn g =>
              [padOrTruncateAxisVar (
                 irfftOptsF32 irOpts (A.mul (A.conj g, w)), ax, inLen)])
          end
          | _ => badArity ctx)
      } [x]
    end

  (* ---- Differentiable Discrete Cosine & Sine Transforms (`F64` and `F32`) ---- *)

  fun invertDctKind (k : Dct.kind) : Dct.kind =
    case k of
      Dct.Type1 => Dct.Type1
    | Dct.Type2 => Dct.Type3
    | Dct.Type3 => Dct.Type2
    | Dct.Type4 => Dct.Type4

  fun r2rLogicalLen (isDst : bool, k : Dct.kind, n : int) : real =
    case k of
      Dct.Type1 => if isDst then Real.fromInt (2 * (n + 1)) else Real.fromInt (2 * (n - 1))
    | _ => Real.fromInt (2 * n)

  fun r2rNormScale (isDst : bool, isInverse : bool, effKind : Dct.kind, nm : Dct.norm, n : int) : real =
    let
      val l = r2rLogicalLen (isDst, effKind, n)
    in
      case nm of
        FftPlan.Unnormalized => 1.0
      | FftPlan.Backward => if isInverse then 1.0 / l else 1.0
      | FftPlan.Forward => if isInverse then 1.0 else 1.0 / l
      | FftPlan.Ortho => 1.0
    end

  fun type1Weights (n : int, interior : real, sc : real) : RealVector.vector =
    RealVector.tabulate (n, fn i =>
      if i = 0 orelse i = n - 1 then sc else interior * sc)

  fun firstWeights (n : int, firstVal : real, sc : real) : RealVector.vector =
    RealVector.tabulate (n, fn i => if i = 0 then firstVal * sc else sc)

  fun lastWeights (n : int, lastVal : real, sc : real) : RealVector.vector =
    RealVector.tabulate (n, fn i => if i = n - 1 then lastVal * sc else sc)

  fun r2rAdjointStepTensor (dt : 'a D.dtype,
                            run1d : Dct.opts1d -> 'a Tensor.t -> 'a Tensor.t,
                            isDst : bool, isInverse : bool, k : Dct.kind,
                            nm : Dct.norm, lim : FftError.limits,
                            rk : int, ax : int, inLen : int, n : int,
                            g : 'a Tensor.t) : 'a Tensor.t =
    let
      val effKind = if isInverse then invertDctKind k else k
      fun call (k', nm', x) = run1d {kind = k', n = NONE, axis = ax, norm = nm', limits = lim} x
      fun scaleBy (sc : real, t : 'a Tensor.t) : 'a Tensor.t =
        if Real.== (sc, 1.0) then t
        else Tensor.mul (t, Tensor.cast dt (Tensor.scalar D.f64 sc))
      val resN =
        case nm of
          FftPlan.Ortho => call (invertDctKind effKind, FftPlan.Ortho, g)
        | _ =>
            let
              val sc = r2rNormScale (isDst, isInverse, effKind, nm, n)
            in
              case (isDst, effKind) of
                (false, Dct.Type1) =>
                  let
                    val wIn = axisWeightTensor (dt, rk, ax, type1Weights (n, 0.5, 1.0))
                    val wOut = axisWeightTensor (dt, rk, ax, type1Weights (n, 2.0, sc))
                  in
                    Tensor.mul (call (Dct.Type1, FftPlan.Unnormalized, Tensor.mul (g, wIn)), wOut)
                  end
              | (false, Dct.Type2) =>
                  let
                    val wIn = axisWeightTensor (dt, rk, ax, firstWeights (n, 2.0, sc))
                  in
                    call (Dct.Type3, FftPlan.Unnormalized, Tensor.mul (g, wIn))
                  end
              | (false, Dct.Type3) =>
                  let
                    val wOut = axisWeightTensor (dt, rk, ax, firstWeights (n, 0.5, sc))
                  in
                    Tensor.mul (call (Dct.Type2, FftPlan.Unnormalized, g), wOut)
                  end
              | (false, Dct.Type4) =>
                  scaleBy (sc, call (Dct.Type4, FftPlan.Unnormalized, g))
              | (true, Dct.Type1) =>
                  scaleBy (sc, call (Dct.Type1, FftPlan.Unnormalized, g))
              | (true, Dct.Type2) =>
                  let
                    val wIn = axisWeightTensor (dt, rk, ax, lastWeights (n, 2.0, sc))
                  in
                    call (Dct.Type3, FftPlan.Unnormalized, Tensor.mul (g, wIn))
                  end
              | (true, Dct.Type3) =>
                  let
                    val wOut = axisWeightTensor (dt, rk, ax, lastWeights (n, 0.5, sc))
                  in
                    Tensor.mul (call (Dct.Type2, FftPlan.Unnormalized, g), wOut)
                  end
              | (true, Dct.Type4) =>
                  scaleBy (sc, call (Dct.Type4, FftPlan.Unnormalized, g))
            end
    in
      padOrTruncateAxisTensor (resN, ax, inLen)
    end

  fun r2rAdjointStepVar (dt : 'a D.dtype,
                         run1dVar : Dct.opts1d -> 'a A.var -> 'a A.var,
                         isDst : bool, isInverse : bool, k : Dct.kind,
                         nm : Dct.norm, lim : FftError.limits,
                         rk : int, ax : int, inLen : int, n : int,
                         g : 'a A.var) : 'a A.var =
    let
      val effKind = if isInverse then invertDctKind k else k
      fun call (k', nm', v) = run1dVar {kind = k', n = NONE, axis = ax, norm = nm', limits = lim} v
      fun scaleBy (sc : real, v : 'a A.var) : 'a A.var =
        if Real.== (sc, 1.0) then v
        else A.mul (v, A.const (Tensor.cast dt (Tensor.scalar D.f64 sc)))
      val resN =
        case nm of
          FftPlan.Ortho => call (invertDctKind effKind, FftPlan.Ortho, g)
        | _ =>
            let
              val sc = r2rNormScale (isDst, isInverse, effKind, nm, n)
            in
              case (isDst, effKind) of
                (false, Dct.Type1) =>
                  let
                    val wIn = A.const (axisWeightTensor (dt, rk, ax, type1Weights (n, 0.5, 1.0)))
                    val wOut = A.const (axisWeightTensor (dt, rk, ax, type1Weights (n, 2.0, sc)))
                  in
                    A.mul (call (Dct.Type1, FftPlan.Unnormalized, A.mul (g, wIn)), wOut)
                  end
              | (false, Dct.Type2) =>
                  let
                    val wIn = A.const (axisWeightTensor (dt, rk, ax, firstWeights (n, 2.0, sc)))
                  in
                    call (Dct.Type3, FftPlan.Unnormalized, A.mul (g, wIn))
                  end
              | (false, Dct.Type3) =>
                  let
                    val wOut = A.const (axisWeightTensor (dt, rk, ax, firstWeights (n, 0.5, sc)))
                  in
                    A.mul (call (Dct.Type2, FftPlan.Unnormalized, g), wOut)
                  end
              | (false, Dct.Type4) =>
                  scaleBy (sc, call (Dct.Type4, FftPlan.Unnormalized, g))
              | (true, Dct.Type1) =>
                  scaleBy (sc, call (Dct.Type1, FftPlan.Unnormalized, g))
              | (true, Dct.Type2) =>
                  let
                    val wIn = A.const (axisWeightTensor (dt, rk, ax, lastWeights (n, 2.0, sc)))
                  in
                    call (Dct.Type3, FftPlan.Unnormalized, A.mul (g, wIn))
                  end
              | (true, Dct.Type3) =>
                  let
                    val wOut = A.const (axisWeightTensor (dt, rk, ax, lastWeights (n, 0.5, sc)))
                  in
                    A.mul (call (Dct.Type2, FftPlan.Unnormalized, g), wOut)
                  end
              | (true, Dct.Type4) =>
                  scaleBy (sc, call (Dct.Type4, FftPlan.Unnormalized, g))
            end
    in
      padOrTruncateAxisVar (resN, ax, inLen)
    end

  fun r2rNdSteps (ctx : string, shp : int list, opts : Dct.optsNd) : (int * int * int) list =
    let
      val rk = List.length shp
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
      fun collect ([], _, acc) = List.rev acc
        | collect ((ax, nOpt) :: rest, curShp, acc) =
            let
              val inLen = List.nth (curShp, ax)
              val n = case nOpt of SOME v => v | NONE => inLen
              val nextShp = replaceAt (curShp, ax, n)
            in
              collect (rest, nextShp, (ax, inLen, n) :: acc)
            end
    in
      collect (specs, shp, [])
    end

  fun dctOpts (opts : Dct.opts1d) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.dctOpts"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dctOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f64, Dct.dctOpts, false, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dctOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f64, dctOpts, false, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and idctOpts (opts : Dct.opts1d) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.idctOpts"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idctOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f64, Dct.dctOpts, false, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idctOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f64, dctOpts, false, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dct x = dctOpts Dct.defaultOpts1d x
  fun idct x = idctOpts Dct.defaultOpts1d x

  fun dctn (opts : Dct.optsNd) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.dctn"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dctn opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f64, Dct.dctOpts, false, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dctn opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f64, dctOpts, false, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun idctn (opts : Dct.optsNd) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.idctn"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idctn opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f64, Dct.dctOpts, false, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idctn opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f64, dctOpts, false, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dct2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.dct2",
        "dct2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else dctn {kind = Dct.Type2, s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun idct2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.idct2",
        "idct2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else idctn {kind = Dct.Type2, s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun dctOptsF32 (opts : Dct.opts1d) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.dctOptsF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dctOptsF32 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f32, Dct.dctOptsF32, false, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dctOptsF32 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f32, dctOptsF32, false, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and idctOptsF32 (opts : Dct.opts1d) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.idctOptsF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idctOptsF32 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f32, Dct.dctOptsF32, false, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idctOptsF32 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f32, dctOptsF32, false, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dctF32 x = dctOptsF32 Dct.defaultOpts1d x
  fun idctF32 x = idctOptsF32 Dct.defaultOpts1d x

  fun dctnF32 (opts : Dct.optsNd) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.dctnF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dctnF32 opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f32, Dct.dctOptsF32, false, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dctnF32 opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f32, dctOptsF32, false, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun idctnF32 (opts : Dct.optsNd) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.idctnF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idctnF32 opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f32, Dct.dctOptsF32, false, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idctnF32 opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f32, dctOptsF32, false, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dstOpts (opts : Dct.opts1d) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.dstOpts"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dstOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f64, Dct.dstOpts, true, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dstOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f64, dstOpts, true, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and idstOpts (opts : Dct.opts1d) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.idstOpts"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idstOpts opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f64, Dct.dstOpts, true, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idstOpts opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f64, dstOpts, true, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dst x = dstOpts Dct.defaultOpts1d x
  fun idst x = idstOpts Dct.defaultOpts1d x

  fun dstn (opts : Dct.optsNd) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.dstn"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dstn opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f64, Dct.dstOpts, true, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dstn opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f64, dstOpts, true, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun idstn (opts : Dct.optsNd) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.idstn"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idstn opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f64, Dct.dstOpts, true, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idstn opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f64, dstOpts, true, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dst2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.dst2",
        "dst2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else dstn {kind = Dct.Type2, s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun idst2 x =
    if A.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.idst2",
        "idst2 requires tensor rank >= 2, got rank " ^ Int.toString (A.rank x))
    else idstn {kind = Dct.Type2, s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits} x

  fun dstOptsF32 (opts : Dct.opts1d) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.dstOptsF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dstOptsF32 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f32, Dct.dstOptsF32, true, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dstOptsF32 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f32, dstOptsF32, true, false, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  and idstOptsF32 (opts : Dct.opts1d) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.idstOptsF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idstOptsF32 opts px
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepTensor (D.f32, Dct.dstOptsF32, true, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idstOptsF32 opts vx
            val ax = normalizeAxis (ctx, rk, #axis opts)
            val inLen = List.nth (shp0, ax)
            val n = case #n opts of SOME v => v | NONE => inLen
          in
            (y, fn g =>
              [r2rAdjointStepVar (D.f32, dstOptsF32, true, true, #kind opts,
                 #norm opts, #limits opts, rk, ax, inLen, n, g)])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun dstF32 x = dstOptsF32 Dct.defaultOpts1d x
  fun idstF32 x = idstOptsF32 Dct.defaultOpts1d x

  fun dstnF32 (opts : Dct.optsNd) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.dstnF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.dstnF32 opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f32, Dct.dstOptsF32, true, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = dstnF32 opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f32, dstOptsF32, true, false, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  fun idstnF32 (opts : Dct.optsNd) (x : A.f32) : A.f32 =
    let
      val ctx = "GradFft.idstnF32"
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Dct.idstnF32 opts px
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepTensor (D.f32, Dct.dstOptsF32, true, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx),
        forwardVar = SOME (fn [vx] =>
          let
            val y = idstnF32 opts vx
            val steps = List.rev (r2rNdSteps (ctx, shp0, opts))
          in
            (y, fn g =>
              [List.foldl (fn ((ax, inLen, n), acc) =>
                 r2rAdjointStepVar (D.f32, dstOptsF32, true, true, #kind opts,
                   #norm opts, #limits opts, rk, ax, inLen, n, acc)) g steps])
          end
          | _ => badArity ctx)
      } [x]
    end

  (* ---- Differentiable STFT, ISTFT & Mel Spectrograms ---- *)

  fun buildCenteredWinVec (lim : FftError.limits, nFft : int, winLenOpt : int option,
                           kind : SpectralWindow.window_kind, sym : SpectralWindow.symmetry)
      : RealVector.vector =
    let
      val winLen = case winLenOpt of SOME w => w | NONE => nFft
      val wSmallT = SpectralWindow.windowWithLimits lim (kind, winLen, sym)
    in
      if winLen = nFft then Tensor.toRealVector wSmallT
      else
        let
          val wSmall = Tensor.toRealVector wSmallT
          val left = (nFft - winLen) div 2
          val arr = RealArray.array (nFft, 0.0)
          fun fill i =
            if i >= winLen then ()
            else (RealArray.update (arr, left + i, RealVector.sub (wSmall, i)); fill (i + 1))
        in
          fill 0;
          RealArray.vector arr
        end
    end

  fun reflectIdx (i : int, n : int) : int =
    if n <= 1 then 0
    else
      let
        val period = 2 * (n - 1)
        val r0 = i mod period
        val r = if r0 < 0 then r0 + period else r0
      in
        if r < n then r else period - r
      end

  fun stftAdjointTensor (opts : Stft.stft_opts, sigLen : int, g : Tensor.c128) : Tensor.f64 =
    let
      val nFft = #nFft opts
      val hop = #hopLength opts
      val onesided = #onesided opts
      val center = #center opts
      val pm = #padMode opts
      val lim = #limits opts
      val winVec = buildCenteredWinVec (lim, nFft, #winLength opts, #window opts, #windowSym opts)
      val gShp = Tensor.shape g
      val rk = List.length gShp
      val batchDims = List.take (gShp, rk - 2)
      val batchCount = List.foldl op * 1 batchDims
      val nBins = List.nth (gShp, rk - 2)
      val numFrames = List.nth (gShp, rk - 1)
      val outShp = batchDims @ [sigLen]
      val outArr = RealArray.array (batchCount * sigLen, 0.0)
    in
      if numFrames = 0 orelse batchCount = 0 then
        Tensor.fromRealVector (outShp, RealArray.vector outArr)
      else
        let
          val leftPad = if center then nFft div 2 else 0
          val gVec = Tensor.toComplex128RealVector g
          val specBuf = RealArray.array (2 * nBins, 0.0)
          val timeBuf = RealArray.array (nFft, 0.0)
          val isEvenN = nFft mod 2 = 0
          val nyqK = nFft div 2
          val (rPlanOpt, rScratchOpt, cPlanOpt, cScratchOpt) =
            if onesided then
              let val p = FftPlan.planRfftWithLimits lim nFft
              in (SOME p, SOME (FftPlan.allocRfftScratch p), NONE, NONE) end
            else
              let val p = FftPlan.planC128WithLimits lim nFft
              in (NONE, NONE, SOME p, SOME (FftPlan.allocScratch p)) end

          fun runBatch b =
            if b >= batchCount then ()
            else
              let
                val gBase = b * nBins * numFrames
                val outBase = b * sigLen
                fun runFrame m =
                  if m >= numFrames then ()
                  else
                    let
                      val () =
                        if onesided then
                          let
                            fun load k =
                              if k >= nBins then ()
                              else
                                let
                                  val src = 2 * (gBase + k * numFrames + m)
                                  val w = if k = 0 orelse (isEvenN andalso k = nyqK) then 1.0 else 0.5
                                in
                                  RealArray.update (specBuf, 2 * k, w * RealVector.sub (gVec, src));
                                  RealArray.update (specBuf, 2 * k + 1, w * RealVector.sub (gVec, src + 1));
                                  load (k + 1)
                                end
                          in
                            load 0;
                            FftPlan.execIrfftInto (valOf rPlanOpt, valOf rScratchOpt)
                              {norm = FftPlan.Unnormalized}
                              {src = RealArray.vector specBuf, dst = timeBuf}
                          end
                        else
                          let
                            fun load k =
                              if k >= nFft then ()
                              else
                                let val src = 2 * (gBase + k * numFrames + m)
                                in
                                  RealArray.update (specBuf, 2 * k, RealVector.sub (gVec, src));
                                  RealArray.update (specBuf, 2 * k + 1, RealVector.sub (gVec, src + 1));
                                  load (k + 1)
                                end
                            fun extract k =
                              if k >= nFft then ()
                              else (
                                RealArray.update (timeBuf, k, RealArray.sub (specBuf, 2 * k));
                                extract (k + 1)
                              )
                          in
                            load 0;
                            FftPlan.execC128InPlace (valOf cPlanOpt, valOf cScratchOpt)
                              {forward = false, norm = FftPlan.Unnormalized} specBuf;
                            extract 0
                          end
                      val pStart = m * hop - leftPad
                      fun accum k =
                        if k >= nFft then ()
                        else
                          let
                            val v = RealArray.sub (timeBuf, k) * RealVector.sub (winVec, k)
                            val idx = pStart + k
                          in
                            if idx >= 0 andalso idx < sigLen then
                              RealArray.update (outArr, outBase + idx,
                                RealArray.sub (outArr, outBase + idx) + v)
                            else
                              (case pm of
                                 Stft.Zero => ()
                               | Stft.Constant _ => ()
                               | Stft.Edge =>
                                   let val ti = if idx < 0 then 0 else sigLen - 1
                                   in
                                     RealArray.update (outArr, outBase + ti,
                                       RealArray.sub (outArr, outBase + ti) + v)
                                   end
                               | Stft.Reflect =>
                                   let val ti = reflectIdx (idx, sigLen)
                                   in
                                     RealArray.update (outArr, outBase + ti,
                                       RealArray.sub (outArr, outBase + ti) + v)
                                   end);
                            accum (k + 1)
                          end
                    in
                      accum 0;
                      runFrame (m + 1)
                    end
              in
                runFrame 0;
                runBatch (b + 1)
              end
          val () = runBatch 0
        in
          Tensor.fromRealVector (outShp, RealArray.vector outArr)
        end
    end

  fun istftAdjointTensor (opts : Stft.istft_opts, numFrames : int, g : Tensor.f64) : Tensor.c128 =
    let
      val nFft = #nFft opts
      val hop = #hopLength opts
      val onesided = #onesided opts
      val center = #center opts
      val nolaTol = #nolaTol opts
      val lim = #limits opts
      val winVec = buildCenteredWinVec (lim, nFft, #winLength opts, #window opts, #windowSym opts)
      val gShp = Tensor.shape g
      val rk = List.length gShp
      val batchDims = List.take (gShp, rk - 1)
      val batchCount = List.foldl op * 1 batchDims
      val outLen = List.nth (gShp, rk - 1)
      val nBins = if onesided then nFft div 2 + 1 else nFft
      val expectedLen = nFft + (numFrames - 1) * hop
      val leftPad = if center then nFft div 2 else 0
      val denom = RealArray.array (expectedLen, 0.0)
      fun fillDenom m =
        if m >= numFrames then ()
        else
          let
            val base = m * hop
            fun lp k =
              if k >= nFft then ()
              else
                let val w = RealVector.sub (winVec, k)
                in
                  RealArray.update (denom, base + k, RealArray.sub (denom, base + k) + w * w);
                  lp (k + 1)
                end
          in
            lp 0;
            fillDenom (m + 1)
          end
      val () = fillDenom 0

      val gVec = Tensor.toRealVector g
      val olaGrad = RealArray.array (expectedLen, 0.0)
      val timeBuf = RealArray.array (if onesided then nFft else 2 * nFft, 0.0)
      val specBuf = RealArray.array (2 * nBins, 0.0)
      val outArr = RealArray.array (2 * batchCount * nBins * numFrames, 0.0)
      val isEvenN = nFft mod 2 = 0
      val nyqK = nFft div 2
      val (rPlanOpt, rScratchOpt, cPlanOpt, cScratchOpt) =
        if onesided then
          let val p = FftPlan.planRfftWithLimits lim nFft
          in (SOME p, SOME (FftPlan.allocRfftScratch p), NONE, NONE) end
        else
          let val p = FftPlan.planC128WithLimits lim nFft
          in (NONE, NONE, SOME p, SOME (FftPlan.allocScratch p)) end

      fun runBatch b =
        if b >= batchCount then ()
        else
          let
            val gBase = b * outLen
            val outBase = b * nBins * numFrames
            fun zeroOla i =
              if i >= expectedLen then ()
              else (RealArray.update (olaGrad, i, 0.0); zeroOla (i + 1))
            val () = zeroOla 0
            fun scatterGrad i =
              if i >= outLen then ()
              else
                let val pos = leftPad + i
                in
                  if pos >= 0 andalso pos < expectedLen then
                    let val d = RealArray.sub (denom, pos)
                    in
                      if d > nolaTol then
                        RealArray.update (olaGrad, pos,
                          RealArray.sub (olaGrad, pos) + RealVector.sub (gVec, gBase + i) / d)
                      else ()
                    end
                  else ();
                  scatterGrad (i + 1)
                end
            val () = scatterGrad 0
            fun runFrame m =
              if m >= numFrames then ()
              else
                let
                  val olaBase = m * hop
                  val () =
                    if onesided then
                      let
                        fun fill k =
                          if k >= nFft then ()
                          else (
                            RealArray.update (timeBuf, k,
                              RealArray.sub (olaGrad, olaBase + k) * RealVector.sub (winVec, k));
                            fill (k + 1)
                          )
                        fun store k =
                          if k >= nBins then ()
                          else
                            let
                              val dst = 2 * (outBase + k * numFrames + m)
                              val w = if k = 0 orelse (isEvenN andalso k = nyqK) then 1.0 else 2.0
                            in
                              RealArray.update (outArr, dst, w * RealArray.sub (specBuf, 2 * k));
                              RealArray.update (outArr, dst + 1, w * RealArray.sub (specBuf, 2 * k + 1));
                              store (k + 1)
                            end
                      in
                        fill 0;
                        FftPlan.execRfftInto (valOf rPlanOpt, valOf rScratchOpt)
                          {norm = FftPlan.Forward}
                          {src = RealArray.vector timeBuf, dst = specBuf};
                        store 0
                      end
                    else
                      let
                        fun fill k =
                          if k >= nFft then ()
                          else (
                            RealArray.update (timeBuf, 2 * k,
                              RealArray.sub (olaGrad, olaBase + k) * RealVector.sub (winVec, k));
                            RealArray.update (timeBuf, 2 * k + 1, 0.0);
                            fill (k + 1)
                          )
                        fun store k =
                          if k >= nFft then ()
                          else
                            let val dst = 2 * (outBase + k * numFrames + m)
                            in
                              RealArray.update (outArr, dst, RealArray.sub (timeBuf, 2 * k));
                              RealArray.update (outArr, dst + 1, RealArray.sub (timeBuf, 2 * k + 1));
                              store (k + 1)
                            end
                      in
                        fill 0;
                        FftPlan.execC128InPlace (valOf cPlanOpt, valOf cScratchOpt)
                          {forward = true, norm = FftPlan.Forward} timeBuf;
                        store 0
                      end
                in
                  runFrame (m + 1)
                end
          in
            runFrame 0;
            runBatch (b + 1)
          end
      val () = runBatch 0
    in
      Tensor.fromComplex128RealVector (batchDims @ [nBins, numFrames], RealArray.vector outArr)
    end

  fun stftAdjointVar (opts : Stft.stft_opts, sigLen : int) (g : A.c128) : A.f64 =
    let
      (* The directional derivative of `stft` with `Constant c` padding is linear
         with `Zero` padding (constant boundary offset has zero derivative). *)
      val optsLin : Stft.stft_opts = {
        nFft = #nFft opts,
        hopLength = #hopLength opts,
        winLength = #winLength opts,
        window = #window opts,
        windowSym = #windowSym opts,
        center = #center opts,
        padMode = case #padMode opts of Stft.Constant _ => Stft.Zero | pm => pm,
        onesided = #onesided opts,
        limits = #limits opts
      }
    in
      A.customVjpHigherOrder {
        forward = (fn [pg] =>
          (stftAdjointTensor (opts, sigLen, pg),
           fn dx => [Stft.stft optsLin dx])
          | _ => badArity "GradFft.stftAdjoint"),
        forwardVar = SOME (fn [vg] =>
          let val y = stftAdjointVar (opts, sigLen) vg
          in (y, fn dx => [stft optsLin dx]) end
          | _ => badArity "GradFft.stftAdjoint")
      } [g]
    end

  and stft (opts : Stft.stft_opts) (x : A.f64) : A.c128 =
    let
      val shp0 = A.shape x
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [px] =>
          let
            val y = Stft.stft opts px
            val sigLen = List.nth (shp0, rk - 1)
          in
            (y, fn g => [stftAdjointTensor (opts, sigLen, g)])
          end
          | _ => badArity "GradFft.stft"),
        forwardVar = SOME (fn [vx] =>
          let
            val y = stft opts vx
            val sigLen = List.nth (shp0, rk - 1)
          in
            (y, fn g => [stftAdjointVar (opts, sigLen) g])
          end
          | _ => badArity "GradFft.stft")
      } [x]
    end

  fun istftAdjointVar (opts : Stft.istft_opts, numFrames : int) (g : A.f64) : A.c128 =
    A.customVjpHigherOrder {
      forward = (fn [pg] =>
        (istftAdjointTensor (opts, numFrames, pg),
         fn dz => [Stft.istft opts dz])
        | _ => badArity "GradFft.istftAdjoint"),
      forwardVar = SOME (fn [vg] =>
        let val y = istftAdjointVar (opts, numFrames) vg
        in (y, fn dz => [istft opts dz]) end
        | _ => badArity "GradFft.istftAdjoint")
    } [g]

  and istft (opts : Stft.istft_opts) (z : A.c128) : A.f64 =
    let
      val shp0 = A.shape z
      val rk = List.length shp0
    in
      A.customVjpHigherOrder {
        forward = (fn [pz] =>
          let
            val y = Stft.istft opts pz
            val numFrames = List.nth (shp0, rk - 1)
          in
            (y, fn g => [istftAdjointTensor (opts, numFrames, g)])
          end
          | _ => badArity "GradFft.istft"),
        forwardVar = SOME (fn [vz] =>
          let
            val y = istft opts vz
            val numFrames = List.nth (shp0, rk - 1)
          in
            (y, fn g => [istftAdjointVar (opts, numFrames) g])
          end
          | _ => badArity "GradFft.istft")
      } [z]
    end

  fun melSpectrogram (opts : Stft.mel_spectrogram_opts) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.melSpectrogram"
      val stOpts = #stft opts
      val power = #power opts
      val () =
        if not (Real.isFinite power) then
          FftError.fail (FftError.NonFiniteInput, ctx, "power must be finite")
        else if not (#onesided stOpts) then
          FftError.fail (FftError.InvalidArgument, ctx,
            "melSpectrogram requires onesided = true in stft options")
        else if power <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "power exponent must be positive")
        else ()
      val fb = Stft.melFilterbank {
        fs = #fs opts,
        nFft = #nFft stOpts,
        nMels = #nMels opts,
        fmin = #fmin opts,
        fmax = #fmax opts,
        scale = #scale opts,
        norm = #norm opts
      }
      val specC = stft stOpts x
      val magPow =
        if Real.== (power, 2.0) then A.absSqC128 specC
        else if Real.== (power, 1.0) then A.absC128 specC
        else
          let
            val pSq = A.absSqC128 specC
            val expC = A.const (Tensor.scalar D.f64 (0.5 * power))
          in
            A.pow (pSq, expC)
          end
    in
      A.matmul (A.const fb, magPow)
    end

  fun logMelSpectrogram (opts : log_mel_opts) (x : A.f64) : A.f64 =
    let
      val ctx = "GradFft.logMelSpectrogram"
      val refVal = #refVal opts
      val amin = #amin opts
      val () =
        if not (Real.isFinite refVal) then
          FftError.fail (FftError.NonFiniteInput, ctx, "refVal must be finite")
        else if refVal <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "refVal must be positive")
        else if not (Real.isFinite amin) then
          FftError.fail (FftError.NonFiniteInput, ctx, "amin must be finite")
        else if amin <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "amin must be positive")
        else ()
      val () =
        case #topDb opts of
          NONE => ()
        | SOME td =>
            if not (Real.isFinite td) then
              FftError.fail (FftError.NonFiniteInput, ctx, "topDb must be finite")
            else if td < 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "topDb must be non-negative")
            else ()
      val mel = melSpectrogram (#mel opts) x
      val scaled =
        if Real.== (refVal, 1.0) then mel
        else A.scale (1.0 / refVal, mel)
      val clamped = A.maximum (scaled, A.const (Tensor.scalar D.f64 amin))
      val tenOverLn10 = 10.0 / Math.ln 10.0
      val db = A.scale (tenOverLn10, A.ln clamped)
    in
      case #topDb opts of
        NONE => db
      | SOME td =>
          if A.size db = 0 then db
          else
            let
              val maxDb = A.max {axes = NONE, keepdims = false} db
              val floorDb = A.sub (maxDb, A.const (Tensor.scalar D.f64 td))
            in
              A.maximum (db, floorDb)
            end
    end

  (* ---- Differentiable FFT Convolution ---- *)

  fun convFullPadWidths (mode : FftConv.conv_mode, shp1 : int list, shp2 : int list) : (int * int) list =
    ListPair.map (fn (d1, d2) =>
      let
        val fullDim = d1 + d2 - 1
        val (outDim, startIdx) =
          case mode of
            FftConv.Full => (fullDim, 0)
          | FftConv.Same => (d1, (d2 - 1) div 2)
          | FftConv.Valid => (Int.abs (d1 - d2) + 1, Int.min (d1, d2) - 1)
          | FftConv.Circular => (d1, 0)
      in
        (startIdx, fullDim - startIdx - outDim)
      end) (shp1, shp2)

  fun fftCorrelateInternal (mode : FftConv.conv_mode) (a : A.f64, b : A.f64) : A.f64 =
    let
      val ctx = "GradFft.fftCorrelate"
    in
      A.customVjpHigherOrder {
        forward = (fn [pa, pb] =>
          let
            val y = FftConv.correlate mode (pa, pb)
          in
            (y, fn g =>
              case mode of
                FftConv.Circular =>
                  [FftConv.convolve FftConv.Circular (g, pb),
                   FftConv.correlate FftConv.Circular (pa, g)]
              | FftConv.Valid =>
                  [FftConv.convolve FftConv.Full (g, pb),
                   FftConv.correlate FftConv.Valid (pa, g)]
              | _ =>
                  FftError.fail (FftError.InvalidArgument, ctx, "unsupported internal correlate mode"))
          end
          | _ => FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val y = fftCorrelateInternal mode (va, vb)
          in
            (y, fn g =>
              case mode of
                FftConv.Circular =>
                  [fftConvolve FftConv.Circular (g, vb),
                   fftCorrelateInternal FftConv.Circular (va, g)]
              | FftConv.Valid =>
                  [fftConvolve FftConv.Full (g, vb),
                   fftCorrelateInternal FftConv.Valid (va, g)]
              | _ =>
                  FftError.fail (FftError.InvalidArgument, ctx, "unsupported internal correlate mode"))
          end
          | _ => FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch"))
      } [a, b]
    end

  and fftConvolve (mode : FftConv.conv_mode) (a : A.f64, b : A.f64) : A.f64 =
    let
      val ctx = "GradFft.fftConvolve"
      val shpA = A.shape a
      val shpB = A.shape b
    in
      A.customVjpHigherOrder {
        forward = (fn [pa, pb] =>
          let
            val y = FftConv.convolve mode (pa, pb)
          in
            (y, fn g =>
              case mode of
                FftConv.Circular =>
                  [FftConv.correlate FftConv.Circular (g, pb),
                   FftConv.correlate FftConv.Circular (g, pa)]
              | _ =>
                  let
                    val widths = convFullPadWidths (mode, shpA, shpB)
                    val gFull =
                      if List.all (fn (l, r) => l = 0 andalso r = 0) widths then g
                      else Tensor.padConstant {widths = widths, value = 0.0} g
                  in
                    [FftConv.correlate FftConv.Valid (gFull, pb),
                     FftConv.correlate FftConv.Valid (gFull, pa)]
                  end)
          end
          | _ => FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val y = fftConvolve mode (va, vb)
          in
            (y, fn g =>
              case mode of
                FftConv.Circular =>
                  [fftCorrelateInternal FftConv.Circular (g, vb),
                   fftCorrelateInternal FftConv.Circular (g, va)]
              | _ =>
                  let
                    val widths = convFullPadWidths (mode, shpA, shpB)
                    val gFull =
                      if List.all (fn (l, r) => l = 0 andalso r = 0) widths then g
                      else A.padConstant {widths = widths, value = 0.0} g
                  in
                    [fftCorrelateInternal FftConv.Valid (gFull, vb),
                     fftCorrelateInternal FftConv.Valid (gFull, va)]
                  end)
          end
          | _ => FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch"))
      } [a, b]
    end

  fun fftConvolve2d (mode : FftConv.conv_mode) (a : A.f64, b : A.f64) : A.f64 =
    if A.rank a <> 2 orelse A.rank b <> 2 then
      FftError.fail (FftError.InvalidShape, "GradFft.fftConvolve2d",
        "fftConvolve2d requires rank-2 tensors, got ranks "
        ^ Int.toString (A.rank a) ^ " and " ^ Int.toString (A.rank b))
    else fftConvolve mode (a, b)

  (* ---- Differentiable Discrete Wavelet Transforms ---- *)

  fun splitLastAxisShape (ctx : string, shp : int list) : int list * int * int =
    case List.rev shp of
      [] => FftError.fail (FftError.InvalidShape, ctx, "expected tensor rank >= 1, got scalar")
    | last :: revPref =>
        let
          val prefix = List.rev revPref
          val outer = List.foldl op * 1 prefix
        in
          (prefix, outer, last)
        end

  fun symExtIdx (n : int, i : int) : int =
    if n = 1 then 0
    else
      let
        val p = 2 * n
        val j = i mod p
      in
        if j >= n then p - 1 - j else j
      end

  fun refExtIdx (n : int, i : int) : int =
    if n = 1 then 0
    else
      let
        val p = 2 * (n - 1)
        val j = i mod p
      in
        if j >= n then p - j else j
      end

  fun dwtAdjoint1dFiber (bank : Wavelet.filter_bank, mode : Wavelet.border_mode,
                         srcGA : RealVector.vector, srcAOff : int,
                         srcGD : RealVector.vector, srcDOff : int,
                         cLen : int, dst : RealArray.array, dstOff : int, n : int) : unit =
    let
      val decLo = #decLo bank
      val decHi = #decHi bank
      val fLen = Vector.length decLo
      fun addTo (idx : int, w : real) : unit =
        let val p = dstOff + idx
        in RealArray.update (dst, p, RealArray.sub (dst, p) + w) end
    in
      case mode of
        Wavelet.Periodization =>
          let
            val n2 = if n mod 2 = 1 then n + 1 else n
            val halfF = fLen div 2
            fun loopK k =
              if k >= cLen then ()
              else
                let
                  val ga = RealVector.sub (srcGA, srcAOff + k)
                  val gd = RealVector.sub (srcGD, srcDOff + k)
                  val base = 2 * k + halfF
                  fun loopJ j =
                    if j >= fLen then ()
                    else
                      let
                        val w = ga * Vector.sub (decLo, j) + gd * Vector.sub (decHi, j)
                        val m = (base - j) mod n2
                        val idx = if m = n then n - 1 else m
                      in
                        addTo (idx, w);
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  loopK (k + 1)
                end
          in
            loopK 0
          end
      | _ =>
          let
            fun loopK k =
              if k >= cLen then ()
              else
                let
                  val ga = RealVector.sub (srcGA, srcAOff + k)
                  val gd = RealVector.sub (srcGD, srcDOff + k)
                  val base = 2 * k + 1
                  fun loopJ j =
                    if j >= fLen then ()
                    else
                      let
                        val w = ga * Vector.sub (decLo, j) + gd * Vector.sub (decHi, j)
                        val i = base - j
                      in
                        if i >= 0 andalso i < n then addTo (i, w)
                        else
                          (case mode of
                             Wavelet.Zero => ()
                           | Wavelet.Constant => addTo (if i < 0 then 0 else n - 1, w)
                           | Wavelet.Symmetric => addTo (symExtIdx (n, i), w)
                           | Wavelet.Reflect => addTo (refExtIdx (n, i), w)
                           | Wavelet.Periodic => addTo (i mod n, w)
                           | Wavelet.Periodization => addTo (i mod n, w)
                           | Wavelet.Smooth =>
                               if n = 1 then addTo (0, w)
                               else if i < 0 then
                                 let val c = Real.fromInt (~i)
                                 in addTo (0, (1.0 + c) * w); addTo (1, ~c * w) end
                               else
                                 let val c = Real.fromInt (i - (n - 1))
                                 in addTo (n - 1, (1.0 + c) * w); addTo (n - 2, ~c * w) end);
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  loopK (k + 1)
                end
          in
            loopK 0
          end
    end

  fun dwtAdjointTensor (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits},
                        inShape : int list, gA : Tensor.f64, gD : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "GradFft.dwtAdjoint"
      val bank = Wavelet.filters (#wavelet opts)
      val (prefix, outer, n) = splitLastAxisShape (ctx, inShape)
      val (_, _, cLen) = splitLastAxisShape (ctx, Tensor.shape gA)
      val vecA = Tensor.toRealVector gA
      val vecD = Tensor.toRealVector gD
      val dst = RealArray.array (outer * n, 0.0)
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else (
          dwtAdjoint1dFiber (bank, #mode opts, vecA, oIdx * cLen, vecD, oIdx * cLen,
                             cLen, dst, oIdx * n, n);
          loopOuter (oIdx + 1)
        )
    in
      loopOuter 0;
      Tensor.fromRealVector (prefix @ [n], RealArray.vector dst)
    end

  fun idwtAdjoint1dFiber (bank : Wavelet.filter_bank, mode : Wavelet.border_mode,
                          srcG : RealVector.vector, srcOff : int, outLen : int,
                          dstGA : RealArray.array, dstAOff : int, hasA : bool,
                          dstGD : RealArray.array, dstDOff : int, hasD : bool,
                          cLen : int) : unit =
    let
      val recLo = #recLo bank
      val recHi = #recHi bank
      val fLen = Vector.length recLo
      fun addTo (arr, off, k, v) =
        let val p = off + k
        in RealArray.update (arr, p, RealArray.sub (arr, p) + v) end
    in
      case mode of
        Wavelet.Periodization =>
          let
            val n2 = 2 * cLen
            val shift = fLen div 2 - 1
            fun loopK k =
              if k >= cLen then ()
              else
                let
                  val base = 2 * k - shift
                  fun loopJ (j, sa, sd) =
                    if j >= fLen then (sa, sd)
                    else
                      let
                        val pos = (base + j) mod n2
                        val g = RealVector.sub (srcG, srcOff + pos)
                      in
                        loopJ (j + 1,
                               if hasA then sa + g * Vector.sub (recLo, j) else sa,
                               if hasD then sd + g * Vector.sub (recHi, j) else sd)
                      end
                  val (sa, sd) = loopJ (0, 0.0, 0.0)
                in
                  if hasA then RealArray.update (dstGA, dstAOff + k, sa) else ();
                  if hasD then RealArray.update (dstGD, dstDOff + k, sd) else ();
                  loopK (k + 1)
                end
          in
            loopK 0
          end
      | _ =>
          let
            val twoCLen = 2 * cLen
            fun loopN n =
              if n >= outLen then ()
              else
                let
                  val g = RealVector.sub (srcG, srcOff + n)
                  val parity = n mod 2
                  val jMin0 = Int.max (0, n + fLen - twoCLen)
                  val jMin = if jMin0 mod 2 = parity then jMin0 else jMin0 + 1
                  val jMax = Int.min (fLen - 1, n + fLen - 2)
                  val nPlusFMinus2 = n + fLen - 2
                  fun loopJ j =
                    if j > jMax then ()
                    else
                      let
                        val k = (nPlusFMinus2 - j) div 2
                      in
                        if hasA then addTo (dstGA, dstAOff, k, g * Vector.sub (recLo, j)) else ();
                        if hasD then addTo (dstGD, dstDOff, k, g * Vector.sub (recHi, j)) else ();
                        loopJ (j + 2)
                      end
                in
                  loopJ jMin;
                  loopN (n + 1)
                end
          in
            loopN 0
          end
    end

  fun idwtAdjointTensor (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits},
                         cShape : int list, hasA : bool, hasD : bool, g : Tensor.f64)
      : Tensor.f64 * Tensor.f64 =
    let
      val ctx = "GradFft.idwtAdjoint"
      val bank = Wavelet.filters (#wavelet opts)
      val (prefix, outer, cLen) = splitLastAxisShape (ctx, cShape)
      val (_, _, outLen) = splitLastAxisShape (ctx, Tensor.shape g)
      val gVec = Tensor.toRealVector g
      val dstA = RealArray.array (if hasA then outer * cLen else 0, 0.0)
      val dstD = RealArray.array (if hasD then outer * cLen else 0, 0.0)
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else (
          idwtAdjoint1dFiber (bank, #mode opts, gVec, oIdx * outLen, outLen,
                              dstA, oIdx * cLen, hasA, dstD, oIdx * cLen, hasD, cLen);
          loopOuter (oIdx + 1)
        )
      val () = loopOuter 0
      val outShp = prefix @ [cLen]
    in
      (if hasA then Tensor.fromRealVector (outShp, RealArray.vector dstA) else Tensor.zeros D.f64 [],
       if hasD then Tensor.fromRealVector (outShp, RealArray.vector dstD) else Tensor.zeros D.f64 [])
    end

  fun dwtAdjointVar (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits},
                     inShape : int list) (gA : A.f64, gD : A.f64) : A.f64 =
    A.customVjpHigherOrder {
      forward = (fn [pgA, pgD] =>
        (dwtAdjointTensor (opts, inShape, pgA, pgD),
         fn dx =>
           let val {cA, cD} = Wavelet.dwt opts dx
           in [cA, cD] end)
        | _ => FftError.fail (FftError.InvalidArgument, "GradFft.dwtAdjoint", "internal arity mismatch")),
      forwardVar = SOME (fn [vgA, vgD] =>
        let val y = dwtAdjointVar (opts, inShape) (vgA, vgD)
        in
          (y, fn dx =>
            let val {cA, cD} = dwt opts dx
            in [cA, cD] end)
        end
        | _ => FftError.fail (FftError.InvalidArgument, "GradFft.dwtAdjoint", "internal arity mismatch"))
    } [gA, gD]

  and dwt (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits})
          (x : A.f64) : {cA : A.f64, cD : A.f64} =
    let
      val inShp = A.shape x
    in
      case A.customVjpMultiHigherOrder {
        forward = (fn [px] =>
          let
            val {cA, cD} = Wavelet.dwt opts px
          in
            ([cA, cD], fn [gA, gD] => [dwtAdjointTensor (opts, inShp, gA, gD)]
                        | _ => FftError.fail (FftError.InvalidArgument, "GradFft.dwt", "internal arity mismatch"))
          end
          | _ => badArity "GradFft.dwt"),
        forwardVar = SOME (fn [vx] =>
          let
            val {cA, cD} = dwt opts vx
          in
            ([cA, cD], fn [gA, gD] => [dwtAdjointVar (opts, inShp) (gA, gD)]
                        | _ => FftError.fail (FftError.InvalidArgument, "GradFft.dwt", "internal arity mismatch"))
          end
          | _ => badArity "GradFft.dwt")
      } [x] of
        [cA, cD] => {cA = cA, cD = cD}
      | _ => FftError.fail (FftError.InvalidArgument, "GradFft.dwt", "internal output arity mismatch")
    end

  fun idwtAdjointVar (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits},
                      cShape : int list, hasA : bool, hasD : bool) (g : A.f64) : A.f64 list =
    A.customVjpMultiHigherOrder {
      forward = (fn [pg] =>
        let
          val (gA, gD) = idwtAdjointTensor (opts, cShape, hasA, hasD, pg)
          val outs =
            case (hasA, hasD) of
              (true, true) => [gA, gD]
            | (true, false) => [gA]
            | (false, true) => [gD]
            | (false, false) => []
          fun pb dxs =
            case (hasA, hasD, dxs) of
              (true, true, [dA, dD]) => [Wavelet.idwt opts {cA = SOME dA, cD = SOME dD}]
            | (true, false, [dA]) => [Wavelet.idwt opts {cA = SOME dA, cD = NONE}]
            | (false, true, [dD]) => [Wavelet.idwt opts {cA = NONE, cD = SOME dD}]
            | _ => FftError.fail (FftError.InvalidArgument, "GradFft.idwtAdjoint", "internal arity mismatch")
        in
          (outs, pb)
        end
        | _ => badArity "GradFft.idwtAdjoint"),
      forwardVar = SOME (fn [vg] =>
        let
          val outs = idwtAdjointVar (opts, cShape, hasA, hasD) vg
          fun pbVar dxs =
            case (hasA, hasD, dxs) of
              (true, true, [dA, dD]) => [idwt opts {cA = SOME dA, cD = SOME dD}]
            | (true, false, [dA]) => [idwt opts {cA = SOME dA, cD = NONE}]
            | (false, true, [dD]) => [idwt opts {cA = NONE, cD = SOME dD}]
            | _ => FftError.fail (FftError.InvalidArgument, "GradFft.idwtAdjoint", "internal arity mismatch")
        in
          (outs, pbVar)
        end
        | _ => badArity "GradFft.idwtAdjoint")
    } [g]

  and idwt (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits})
           {cA : A.f64 option, cD : A.f64 option} : A.f64 =
    let
      val ctx = "GradFft.idwt"
    in
      case (cA, cD) of
        (NONE, NONE) =>
          FftError.fail (FftError.InvalidArgument, ctx, "at least one of cA or cD must be SOME")
      | (SOME a, NONE) =>
          let val cShp = A.shape a
          in
            A.customVjpHigherOrder {
              forward = (fn [pa] =>
                (Wavelet.idwt opts {cA = SOME pa, cD = NONE},
                 fn g => [#1 (idwtAdjointTensor (opts, cShp, true, false, g))])
                | _ => badArity ctx),
              forwardVar = SOME (fn [va] =>
                (idwt opts {cA = SOME va, cD = NONE},
                 fn g => idwtAdjointVar (opts, cShp, true, false) g)
                | _ => badArity ctx)
            } [a]
          end
      | (NONE, SOME d) =>
          let val cShp = A.shape d
          in
            A.customVjpHigherOrder {
              forward = (fn [pd] =>
                (Wavelet.idwt opts {cA = NONE, cD = SOME pd},
                 fn g => [#2 (idwtAdjointTensor (opts, cShp, false, true, g))])
                | _ => badArity ctx),
              forwardVar = SOME (fn [vd] =>
                (idwt opts {cA = NONE, cD = SOME vd},
                 fn g => idwtAdjointVar (opts, cShp, false, true) g)
                | _ => badArity ctx)
            } [d]
          end
      | (SOME a, SOME d) =>
          let val cShp = A.shape a
          in
            A.customVjpHigherOrder {
              forward = (fn [pa, pd] =>
                (Wavelet.idwt opts {cA = SOME pa, cD = SOME pd},
                 fn g =>
                   let val (gA, gD) = idwtAdjointTensor (opts, cShp, true, true, g)
                   in [gA, gD] end)
                | _ => FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch")),
              forwardVar = SOME (fn [va, vd] =>
                (idwt opts {cA = SOME va, cD = SOME vd},
                 fn g => idwtAdjointVar (opts, cShp, true, true) g)
                | _ => FftError.fail (FftError.InvalidArgument, ctx, "internal arity mismatch"))
            } [a, d]
          end
    end

  fun wavedec (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode,
                       level : int option, limits : FftError.limits})
              (x : A.f64) : A.f64 list =
    let
      val ctx = "GradFft.wavedec"
      val lim = #limits opts
      val shp = A.shape x
      val (_, outer, n) = splitLastAxisShape (ctx, shp)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input axis length must be positive, got " ^ Int.toString n)
        else ()
      val lvl =
        case #level opts of
          SOME l => l
        | NONE => Wavelet.dwtMaxLevel {dataLen = n, wavelet = #wavelet opts}
      val () =
        if lvl < 0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "decomposition level must be non-negative, got " ^ Int.toString lvl)
        else if lvl > #maxWaveletLevel lim then
          FftError.fail (FftError.LimitExceeded, ctx,
            "decomposition level " ^ Int.toString lvl ^ " exceeds maxWaveletLevel ("
            ^ Int.toString (#maxWaveletLevel lim) ^ ")")
        else ()
      val bank = Wavelet.filters (#wavelet opts)
      val fLen = Vector.length (#decLo bank)
      val () =
        if List.length shp > #maxRank lim then
          FftError.fail (FftError.LimitExceeded, ctx,
            "rank " ^ Int.toString (List.length shp) ^ " exceeds maxRank ("
            ^ Int.toString (#maxRank lim) ^ ")")
        else ()
      val outerInf = IntInf.fromInt outer
      fun dwtOutLen (curN : int) : int =
        case #mode opts of
          Wavelet.Periodization => (curN + 1) div 2
        | _ => (curN + fLen - 1) div 2
      fun predictElems (curN, remLvl, accInf) =
        if remLvl <= 0 then
          IntInf.+ (accInf, IntInf.* (outerInf, IntInf.fromInt curN))
        else
          let
            val nextN = dwtOutLen curN
          in
            predictElems (nextN, remLvl - 1,
              IntInf.+ (accInf, IntInf.* (outerInf, IntInf.fromInt nextN)))
          end
      val totalElemsInf = predictElems (n, lvl, IntInf.fromInt 0)
      val () =
        if IntInf.> (totalElemsInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "multilevel DWT element count " ^ IntInf.toString totalElemsInf
            ^ " exceeds maxElements (" ^ IntInf.toString (#maxElements lim) ^ ")")
        else ()
      val dwtOpts = {wavelet = #wavelet opts, mode = #mode opts, limits = lim}
      fun step (remLvl, curA, detailsRev) =
        if remLvl <= 0 then curA :: detailsRev
        else
          let val {cA, cD} = dwt dwtOpts curA
          in step (remLvl - 1, cA, cD :: detailsRev) end
    in
      step (lvl, x, [])
    end

  fun sliceLastAxisVar (x : A.f64, targetLen : int) : A.f64 =
    let
      val shp = A.shape x
      val rk = List.length shp
      val curLen = List.nth (shp, rk - 1)
    in
      if curLen = targetLen then x
      else
        let
          val items = List.tabulate (rk, fn i =>
            if i = rk - 1 then Tensor.Range {start = SOME 0, stop = SOME targetLen, step = NONE}
            else Tensor.All)
        in
          A.slice (x, items)
        end
    end

  fun waverec (opts : {wavelet : Wavelet.family, mode : Wavelet.border_mode, limits : FftError.limits})
              (coeffs : A.f64 list) : A.f64 =
    let
      val ctx = "GradFft.waverec"
      val lim = #limits opts
      val _ = Wavelet.filters (#wavelet opts)
    in
      case coeffs of
        [] => FftError.fail (FftError.InvalidArgument, ctx, "coefficient list must be non-empty")
      | [cA] =>
          let
            val (_, _, n) = splitLastAxisShape (ctx, A.shape cA)
            val () = if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "non-positive length") else ()
            val _ = Wavelet.waverec opts [A.primal cA]
          in
            cA
          end
      | cA :: rest =>
          let
            val nLevels = List.length rest
            val () =
              if nLevels > #maxWaveletLevel lim then
                FftError.fail (FftError.LimitExceeded, ctx,
                  "decomposition level " ^ Int.toString nLevels ^ " exceeds maxWaveletLevel ("
                  ^ Int.toString (#maxWaveletLevel lim) ^ ")")
              else ()
            val idwtOpts = {wavelet = #wavelet opts, mode = #mode opts, limits = lim}
            fun loop (curA, ds) =
              case ds of
                [] => curA
              | d :: dRest =>
                  let
                    val (_, _, aLen) = splitLastAxisShape (ctx, A.shape curA)
                    val (_, _, dLen) = splitLastAxisShape (ctx, A.shape d)
                    val curA' =
                      if aLen = dLen then curA
                      else if aLen = dLen + 1 then sliceLastAxisVar (curA, dLen)
                      else FftError.fail (FftError.ShapeMismatch, ctx,
                             "approximation length " ^ Int.toString aLen
                             ^ " incompatible with detail length " ^ Int.toString dLen)
                    val recA = idwt idwtOpts {cA = SOME curA', cD = SOME d}
                  in
                    loop (recA, dRest)
                  end
          in
            loop (cA, rest)
          end
    end
end
