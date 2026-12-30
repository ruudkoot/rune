(* Synchronized multi-tier speech visualization combining time-domain waveform,
   adaptive VAD spans, dB log-Mel spectrogram heatmap, overlaid YIN F0 contour,
   and Praat-style word and phoneme time-alignment tiers.

   Implements: NLP_VIZ_SPEECH *)
structure NlpVizSpeech :> NLP_VIZ_SPEECH =
struct
  structure G = Geom2d
  structure DP = DrawPath
  structure T = NlpVizTheme

  type phoneme_span = {
    label : string,
    startSec : real,
    endSec : real
  }

  type speech_config = {
    book : FontBook.t,
    theme : T.t,
    widthPt : real,
    title : string option,
    showWaveform : bool,
    showSpectrogram : bool,
    showF0 : bool,
    showVad : bool,
    nFft : int,
    hopLength : int,
    nMels : int,
    fminHz : real,
    fmaxHz : real,
    melScale : SpeechFeature.mel_scale,
    pitchRangeHz : real * real,
    vadOptions : SpeechVad.options
  }

  fun defaultSpeechConfig (book : FontBook.t) : speech_config = {
    book = book,
    theme = T.light,
    widthPt = 520.0,
    title = NONE,
    showWaveform = true,
    showSpectrogram = true,
    showF0 = true,
    showVad = true,
    nFft = 512,
    hopLength = 160,
    nMels = 48,
    fminHz = 50.0,
    fmaxHz = 8000.0,
    melScale = SpeechFeature.Slaney,
    pitchRangeHz = (60.0, 350.0),
    vadOptions = SpeechVad.defaultOptions
  }

  (* ---- Typography and formatting helpers ---- *)

  fun withBold (base : VizTheme.t, bold : bool) : VizTheme.t =
    if not bold then base
    else
      let
        val tp = #typeface base
        val prose = #prose tp
      in
        {
          name = #name base,
          background = #background base,
          surface = #surface base,
          foreground = #foreground base,
          mutedForeground = #mutedForeground base,
          borderColor = #borderColor base,
          typeface = {
            prose = {
              families = #families prose,
              weight = 700,
              slant = #slant prose,
              stretch = #stretch prose,
              monospace = #monospace prose
            },
            mathFamily = #mathFamily tp,
            scaleMathToExHeight = #scaleMathToExHeight tp
          },
          titleSizePt = #titleSizePt base,
          subtitleSizePt = #subtitleSizePt base,
          labelSizePt = #labelSizePt base,
          smallSizePt = #smallSizePt base,
          palette = #palette base,
          colormap = #colormap base,
          divergingColormap = #divergingColormap base
        }
      end

  fun layoutLabel (book : FontBook.t, base : VizTheme.t, sizePt : real,
                   bold : bool, align : FontLayout.align, s : string) : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = withBold (base, bold),
      sizePt = sizePt,
      maxWidthPt = NONE,
      align = align,
      tabularNums = true
    } s

  fun fmtReal (dec : int, r : real) : string =
    if not (Real.isFinite r) then "n/a"
    else
      let val raw = Real.fmt (StringCvt.FIX (SOME dec)) r
      in CharVector.map (fn #"~" => #"-" | c => c) raw end

  (* ---- Pure SML radix-2 FFT & Mel spectrogram ---- *)

  val maxFftSize : int = 65536
  val maxMelBins : int = 4096
  val maxSpecCols : int = 4096

  fun nextPow2 (n : int) : int =
    let
      fun loop p =
        if p >= n orelse p >= maxFftSize then p
        else loop (p * 2)
    in
      loop 1
    end

  fun hzToMel (scale : SpeechFeature.mel_scale, f : real) : real =
    case scale of
      SpeechFeature.Htk => 2595.0 * Math.log10 (1.0 + f / 700.0)
    | SpeechFeature.Slaney =>
        let
          val fSp = 200.0 / 3.0
          val minLogHz = 1000.0
          val minLogMel = minLogHz / fSp
          val logStep = Math.ln 6.4 / 27.0
        in
          if f >= minLogHz then minLogMel + Math.ln (f / minLogHz) / logStep
          else f / fSp
        end

  fun melToHz (scale : SpeechFeature.mel_scale, m : real) : real =
    case scale of
      SpeechFeature.Htk => 700.0 * (Math.pow (10.0, m / 2595.0) - 1.0)
    | SpeechFeature.Slaney =>
        let
          val fSp = 200.0 / 3.0
          val minLogHz = 1000.0
          val minLogMel = minLogHz / fSp
          val logStep = Math.ln 6.4 / 27.0
        in
          if m >= minLogMel then minLogHz * Math.exp (logStep * (m - minLogMel))
          else fSp * m
        end

  fun buildMelFilterbank (scale : SpeechFeature.mel_scale, nFft : int, nMels : int,
                          sampleRate : int, fmin : real, fmax : real) : real vector vector =
    let
      val nBins = nFft div 2 + 1
      val nyquist = Real.fromInt sampleRate * 0.5
      val loMel = hzToMel (scale, Real.max (0.0, fmin))
      val hiMel = hzToMel (scale, Real.min (nyquist, fmax))
      val melPts = Vector.tabulate (nMels + 2, fn i =>
        loMel + (Real.fromInt i / Real.fromInt (nMels + 1)) * (hiMel - loMel))
      val hzPts = Vector.map (fn m => melToHz (scale, m)) melPts
      val fftFreqs = Vector.tabulate (nBins, fn k =>
        Real.fromInt k * nyquist / Real.fromInt (nFft div 2))
    in
      Vector.tabulate (nMels, fn m =>
        let
          val fLeft = Vector.sub (hzPts, m)
          val fCenter = Vector.sub (hzPts, m + 1)
          val fRight = Vector.sub (hzPts, m + 2)
          val enorm =
            case scale of
              SpeechFeature.Slaney =>
                let val d = fRight - fLeft
                in if d > 1.0e~12 then 2.0 / d else 1.0 end
            | SpeechFeature.Htk => 1.0
        in
          Vector.tabulate (nBins, fn k =>
            let
              val fk = Vector.sub (fftFreqs, k)
              val w =
                if fk >= fLeft andalso fk <= fCenter andalso fCenter > fLeft then
                  (fk - fLeft) / (fCenter - fLeft)
                else if fk > fCenter andalso fk <= fRight andalso fRight > fCenter then
                  (fRight - fk) / (fRight - fCenter)
                else 0.0
            in
              Real.max (0.0, w * enorm)
            end)
        end)
    end

  fun fftPowerSpectrum (reArr : real array, imArr : real array, n : int) : unit =
    let
      (* In-place bit-reversal *)
      fun bitRev (i, j) =
        if i >= n then ()
        else
          let
            val () =
              if i < j then
                let
                  val tr = Array.sub (reArr, i)
                  val ti = Array.sub (imArr, i)
                in
                  Array.update (reArr, i, Array.sub (reArr, j));
                  Array.update (imArr, i, Array.sub (imArr, j));
                  Array.update (reArr, j, tr);
                  Array.update (imArr, j, ti)
                end
              else ()
            fun nextJ (bit, jj) =
              if bit > 0 andalso jj >= bit then nextJ (bit div 2, jj - bit)
              else jj + bit
          in
            bitRev (i + 1, nextJ (n div 2, j))
          end
      val () = bitRev (0, 0)

      fun stage len =
        if len > n then ()
        else
          let
            val half = len div 2
            val ang = ~2.0 * Math.pi / Real.fromInt len
            val wLenRe = Math.cos ang
            val wLenIm = Math.sin ang
            fun block i =
              if i >= n then ()
              else
                let
                  fun butterfly (j, wRe, wIm) =
                    if j >= half then ()
                    else
                      let
                        val idx0 = i + j
                        val idx1 = idx0 + half
                        val uRe = Array.sub (reArr, idx0)
                        val uIm = Array.sub (imArr, idx0)
                        val vRe0 = Array.sub (reArr, idx1)
                        val vIm0 = Array.sub (imArr, idx1)
                        val tRe = vRe0 * wRe - vIm0 * wIm
                        val tIm = vRe0 * wIm + vIm0 * wRe
                        val () = Array.update (reArr, idx0, uRe + tRe)
                        val () = Array.update (imArr, idx0, uIm + tIm)
                        val () = Array.update (reArr, idx1, uRe - tRe)
                        val () = Array.update (imArr, idx1, uIm - tIm)
                        val nwRe = wRe * wLenRe - wIm * wLenIm
                        val nwIm = wRe * wLenIm + wIm * wLenRe
                      in
                        butterfly (j + 1, nwRe, nwIm)
                      end
                in
                  butterfly (0, 1.0, 0.0);
                  block (i + len)
                end
          in
            block 0;
            stage (len * 2)
          end
    in
      stage 2
    end

  fun extractMonoSamples (a : Audio.t) : real vector =
    let
      val n = Audio.frameCount a
      val ch = Audio.channelCount a
      fun clean (v : real) : real = if Real.isFinite v then v else 0.0
    in
      if ch <= 0 then Vector.tabulate (n, fn _ => 0.0)
      else if ch = 1 then
        Vector.tabulate (n, fn i => clean (Audio.getSampleF64 (a, i, 0)))
      else
        let val invCh = 1.0 / Real.fromInt ch
        in
          Vector.tabulate (n, fn i =>
            let
              fun sumCh (c, acc) =
                if c >= ch then clean (acc * invCh)
                else sumCh (c + 1, acc + clean (Audio.getSampleF64 (a, i, c)))
            in
              sumCh (0, 0.0)
            end)
        end
    end

  fun logMelSpectrogram {nFft, hopLength, nMels, fminHz, fmaxHz, scale} (a : Audio.t)
      : {frames : real vector vector, durationSec : real, minDb : real, maxDb : real} =
    let
      val sr = Audio.sampleRate a
      val nyquist = Real.fromInt sr * 0.5
      val () =
        if sr <= 0 then
          SpeechError.fail (SpeechError.AudioFormat, "NlpVizSpeech.logMelSpectrogram: non-positive sampleRate")
        else if nFft < 16 orelse nFft > maxFftSize
                orelse hopLength < 1 orelse nMels < 1 orelse nMels > maxMelBins then
          SpeechError.fail (SpeechError.AudioFormat, "NlpVizSpeech.logMelSpectrogram: invalid nFft/hopLength/nMels")
        else if not (Real.isFinite fminHz) orelse not (Real.isFinite fmaxHz)
                orelse fminHz < 0.0 orelse fmaxHz <= fminHz orelse fminHz >= nyquist then
          SpeechError.fail (SpeechError.AudioFormat, "NlpVizSpeech.logMelSpectrogram: invalid fminHz/fmaxHz")
        else ()
      val nFftPow = nextPow2 nFft
      val fmaxClamped = Real.min (nyquist, fmaxHz)
      val samples = extractMonoSamples a
      val nSamples = Vector.length samples
      val durSec = Audio.durationSeconds a
    in
      if nSamples = 0 then
        {frames = Vector.fromList [], durationSec = 0.0, minDb = ~80.0, maxDb = 0.0}
      else
        let
          val win = SpeechFeature.window (SpeechFeature.Hann, nFftPow)
          val fb = buildMelFilterbank (scale, nFftPow, nMels, sr, fminHz, fmaxClamped)
          val nBins = nFftPow div 2 + 1
          val nFrames =
            if nSamples <= nFftPow then 1
            else 1 + (nSamples - nFftPow) div hopLength
          val reArr = Array.array (nFftPow, 0.0)
          val imArr = Array.array (nFftPow, 0.0)
          val powArr = Array.array (nBins, 0.0)
          val minDbRef = ref 1.0e9
          val maxDbRef = ref ~1.0e9
          val inv10 = 10.0 / Math.ln 10.0

          val melFrames = Vector.tabulate (nFrames, fn t =>
            let
              val start = t * hopLength
              fun fill j =
                if j >= nFftPow then ()
                else
                  let
                    val idx = start + j
                    val s = if idx < nSamples then Vector.sub (samples, idx) else 0.0
                    val w = Vector.sub (win, j)
                  in
                    Array.update (reArr, j, s * w);
                    Array.update (imArr, j, 0.0);
                    fill (j + 1)
                  end
              val () = fill 0
              val () = fftPowerSpectrum (reArr, imArr, nFftPow)
              fun calcPow k =
                if k >= nBins then ()
                else
                  let
                    val vr = Array.sub (reArr, k)
                    val vi = Array.sub (imArr, k)
                  in
                    Array.update (powArr, k, vr * vr + vi * vi);
                    calcPow (k + 1)
                  end
              val () = calcPow 0
            in
              Vector.tabulate (nMels, fn m =>
                let
                  val row = Vector.sub (fb, m)
                  fun dot (k, acc) =
                    if k >= nBins then acc
                    else dot (k + 1, acc + Vector.sub (row, k) * Array.sub (powArr, k))
                  val e = Real.max (1.0e~10, dot (0, 0.0))
                  val db = inv10 * Math.ln e
                  val () = if db < !minDbRef then minDbRef := db else ()
                  val () = if db > !maxDbRef then maxDbRef := db else ()
                in
                  db
                end)
            end)
          val mxDb = if !maxDbRef > ~1.0e8 then !maxDbRef else 0.0
          val mnDb = Real.max (mxDb - 80.0, !minDbRef)
        in
          {frames = melFrames, durationSec = durSec, minDb = mnDb, maxDb = mxDb}
        end
    end

  (* ---- Synchronized multi-tier speech figure ---- *)

  fun speechToDraw (cfg : speech_config)
      ({audio, transcript, phonemes} : {
        audio : Audio.t,
        transcript : SpeechTranscript.t option,
        phonemes : phoneme_span list
      }) : Draw.scene =
    let
      val () =
        if not (Real.isFinite (#widthPt cfg)) orelse #widthPt cfg <= 0.0 then
          SpeechError.fail (SpeechError.AudioFormat, "NlpVizSpeech.speechToDraw: widthPt must be positive")
        else ()
      val th = #theme cfg
      val base = #base th
      val book = #book cfg
      val bg = #background base
      val fg = #foreground base
      val muted = #mutedForeground base
      val w = Real.max (260.0, #widthPt cfg)
      val padX = 16.0
      val padY = 14.0
      val titleH = case #title cfg of SOME _ => 24.0 | NONE => 0.0
      val leftAxisW = 46.0
      val rightCbW = if #showSpectrogram cfg then 64.0 else 18.0
      val plotX0 = padX + leftAxisW
      val plotX1 = w - padX - rightCbW
      val plotW = Real.max (100.0, plotX1 - plotX0)

      val nSamples = Audio.frameCount audio
      val sr = Audio.sampleRate audio
      val durSec =
        let
          fun maxFin (x, acc) = if Real.isFinite x andalso x > acc then x else acc
          val aDur = Audio.durationSeconds audio
          val trDur = case transcript of SOME tr => SpeechTranscript.durationSec tr | NONE => 0.0
          val phDur = List.foldl (fn (p, mx) => maxFin (#endSec p, mx)) 0.0 phonemes
          val mx = maxFin (aDur, maxFin (trDur, phDur))
        in
          if mx > 1.0e~6 then mx else 1.0
        end

      val titleNodes =
        case #title cfg of
          NONE => []
        | SOME t =>
            let val p = layoutLabel (book, base, #titleSizePt base, true, FontLayout.AlignLeft, t)
            in [Draw.Paragraph {origin = G.pt (padX, padY), paragraph = p, paint = Draw.Solid fg}] end

      (* Compute tier vertical layout *)
      val hasWords =
        case transcript of
          NONE => false
        | SOME tr => not (List.null (SpeechTranscript.segments tr))
      val hasPhonemes = not (List.null phonemes)
      val waveH = if #showWaveform cfg then 66.0 else 0.0
      val specH = if #showSpectrogram cfg then 108.0 else 0.0
      val wordH = if hasWords then 26.0 else 0.0
      val phonH = if hasPhonemes then 26.0 else 0.0
      val tierGap = 8.0

      val yStart = padY + titleH
      val waveY0 = yStart
      val waveY1 = waveY0 + waveH
      val specY0 = if #showWaveform cfg then waveY1 + tierGap else yStart
      val specY1 = specY0 + specH
      val wordY0 = if #showSpectrogram cfg then specY1 + tierGap
                   else if #showWaveform cfg then waveY1 + tierGap else yStart
      val wordY1 = wordY0 + wordH
      val phonY0 = if hasWords then wordY1 + 4.0 else wordY0
      val phonY1 = phonY0 + phonH
      val axisBottomY =
        if hasPhonemes then phonY1
        else if hasWords then wordY1
        else if #showSpectrogram cfg then specY1
        else if #showWaveform cfg then waveY1
        else yStart + 40.0
      val timeAxisH = 22.0
      val h = axisBottomY + timeAxisH + padY

      fun secToX (t : real) : real =
        if not (Real.isFinite t) then plotX0
        else
          let val u = Real.max (0.0, Real.min (1.0, t / durSec))
          in plotX0 + u * plotW end

      val nodesAcc : Draw.node list ref = ref []
      fun emit (n : Draw.node) = nodesAcc := n :: (!nodesAcc)

      fun drawTierLabel (y0 : real, y1 : real, s : string) =
        let
          val p = layoutLabel (book, base, 7.6, true, FontLayout.AlignRight, s)
          val cy = 0.5 * (y0 + y1 - #heightPt p)
        in
          emit (Draw.Paragraph {origin = G.pt (plotX0 - #widthPt p - 6.0, cy), paragraph = p, paint = Draw.Solid muted})
        end

      fun drawBoxFrame (y0 : real, y1 : real, bgOpt : Color.t option) =
        let
          val bx : G.box = {minX = plotX0, minY = y0, maxX = plotX1, maxY = y1}
          val style : DP.stroke_style = {
            widthPt = 0.75, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0
          }
        in
          case bgOpt of
            SOME fc =>
              emit (Draw.FillAndStroke {
                contours = DP.rect bx, rule = Draw.NonZero, fill = Draw.Solid fc,
                style = style, stroke = Draw.Solid (#tierBorder th)
              })
          | NONE =>
              emit (Draw.Stroke {contours = DP.rect bx, style = style, paint = Draw.Solid (#tierBorder th)})
        end

      (* ---- Tier 1: Waveform + VAD shading ---- *)
      val () =
        if #showWaveform cfg then
          let
            val () = drawBoxFrame (waveY0, waveY1, SOME (#tierBg th))
            val () = drawTierLabel (waveY0, waveY1, "Wave")
            val midY = 0.5 * (waveY0 + waveY1)
            (* Zero line *)
            val () = emit (Draw.Stroke {
              contours = DP.polyline (Vector.fromList [G.pt (plotX0, midY), G.pt (plotX1, midY)]),
              style = {widthPt = 0.5, cap = DP.CapButt, join = DP.JoinRound, dash = [3.0, 2.0], dashOffset = 0.0},
              paint = Draw.Solid (#tierBorder th)
            })
            (* VAD intervals *)
            val () =
              if #showVad cfg andalso nSamples > 0 then
                let
                  val segs = SpeechVad.detect (#vadOptions cfg) audio
                in
                  List.app (fn (seg : SpeechVad.segment) =>
                    let
                      val x0 = secToX (#startSec seg)
                      val x1 = secToX (#endSec seg)
                    in
                      if x1 > x0 + 0.5 then
                        emit (Draw.FillAndStroke {
                          contours = DP.rect {minX = x0, minY = waveY0, maxX = x1, maxY = waveY1},
                          rule = Draw.NonZero,
                          fill = Draw.Solid (#vadFill th),
                          style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [2.5, 2.0], dashOffset = 0.0},
                          stroke = Draw.Solid (#vadBorder th)
                        })
                      else ()
                    end) segs
                end
              else ()
            (* Waveform min/max envelope across pixel columns *)
            val () =
              if nSamples > 0 then
                let
                  val samples = extractMonoSamples audio
                  val nCols = Int.max (32, Int.min (240, Real.round plotW))
                  val halfAmp = 0.45 * waveH
                  val maxAbs = Real.max (0.05, Vector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 samples)
                  val nSamplesR = Real.fromInt nSamples
                  val nColsR = Real.fromInt nCols
                  fun colStart c =
                    Int.max (0, Int.min (nSamples - 1, Real.floor (Real.fromInt c * nSamplesR / nColsR)))
                  fun colEnd (c, s0) =
                    Int.min (nSamples, Int.max (s0 + 1, Real.floor (Real.fromInt (c + 1) * nSamplesR / nColsR)))
                  val ptsTop = Vector.tabulate (nCols, fn c =>
                    let
                      val s0 = colStart c
                      val s1 = colEnd (c, s0)
                      fun peak (i, mx) =
                        if i >= s1 then mx
                        else peak (i + 1, Real.max (mx, Vector.sub (samples, i)))
                      val p = peak (s0 + 1, Vector.sub (samples, s0)) / maxAbs
                      val x = plotX0 + (Real.fromInt c + 0.5) / nColsR * plotW
                    in
                      G.pt (x, midY - p * halfAmp)
                    end)
                  val ptsBot = Vector.tabulate (nCols, fn c =>
                    let
                      val cRev = nCols - 1 - c
                      val s0 = colStart cRev
                      val s1 = colEnd (cRev, s0)
                      fun trough (i, mn) =
                        if i >= s1 then mn
                        else trough (i + 1, Real.min (mn, Vector.sub (samples, i)))
                      val p = trough (s0 + 1, Vector.sub (samples, s0)) / maxAbs
                      val x = plotX0 + (Real.fromInt cRev + 0.5) / nColsR * plotW
                    in
                      G.pt (x, midY - p * halfAmp)
                    end)
                  val polyPts = Vector.concat [ptsTop, ptsBot]
                in
                  emit (Draw.Fill {
                    contours = DP.polygon polyPts,
                    rule = Draw.NonZero,
                    paint = Draw.Solid (Color.withAlpha 0.85 (#waveformColor th))
                  })
                end
              else ()
          in
            ()
          end
        else ()

      (* ---- Tier 2: Log-Mel Spectrogram + YIN F0 overlay ---- *)
      val () =
        if #showSpectrogram cfg then
          let
            val () = drawTierLabel (specY0, specY1, "Mel (Hz)")
            val specRes = logMelSpectrogram {
              nFft = #nFft cfg,
              hopLength = #hopLength cfg,
              nMels = #nMels cfg,
              fminHz = #fminHz cfg,
              fmaxHz = #fmaxHz cfg,
              scale = #melScale cfg
            } audio
            val melFrames = #frames specRes
            val nF = Vector.length melFrames
            val nM = #nMels cfg
            val mnDb = #minDb specRes
            val mxDb = #maxDb specRes
            val dbSpan = Real.max (1.0e~6, mxDb - mnDb)

            val () =
              if nF > 0 andalso nM > 0 then
                let
                  val imgW = Int.min (nF, maxSpecCols)
                  val img = Image.tabulate {
                    width = imgW, height = nM, layout = Image.Rgba8,
                    colorSpace = Image.SRgb, alpha = Image.Unassociated
                  } (fn (px, py) =>
                    let
                      val mIdx = (nM - 1) - py
                      val fIdx =
                        if imgW = nF then px
                        else Int.min (nF - 1, Real.floor (Real.fromInt px * Real.fromInt nF / Real.fromInt imgW))
                      val db = Vector.sub (Vector.sub (melFrames, fIdx), mIdx)
                      val norm = Real.max (0.0, Real.min (1.0, (db - mnDb) / dbSpan))
                      val col = T.sampleSpectrogram th norm
                      val {r, g, b, a} = Color.toSrgb col
                    in
                      (r, g, b, a)
                    end)
                in
                  emit (Draw.Raster {
                    image = img,
                    dest = {minX = plotX0, minY = specY0, maxX = plotX1, maxY = specY1},
                    bilinear = true
                  })
                end
              else
                drawBoxFrame (specY0, specY1, SOME (#tierBg th))

            (* Mel frequency axis ticks on left *)
            val nyquist = Real.fromInt sr * 0.5
            val fTop = Real.min (nyquist, #fmaxHz cfg)
            val fBotP = layoutLabel (book, base, 6.8, false, FontLayout.AlignRight, fmtReal (0, #fminHz cfg))
            val fTopP = layoutLabel (book, base, 6.8, false, FontLayout.AlignRight, fmtReal (1, fTop / 1000.0) ^ "k")
            val () = emit (Draw.Paragraph {origin = G.pt (plotX0 - #widthPt fTopP - 4.0, specY0), paragraph = fTopP, paint = Draw.Solid muted})
            val () = emit (Draw.Paragraph {origin = G.pt (plotX0 - #widthPt fBotP - 4.0, specY1 - #heightPt fBotP), paragraph = fBotP, paint = Draw.Solid muted})

            (* Colorbar on right *)
            val cbCmap = if List.null (#spectrogramCmap th) then ColorPalette.magma else #spectrogramCmap th
            val cbN = VizLegend.buildColorbar {
              book = book,
              theme = base,
              rect = {minX = plotX1 + 10.0, minY = specY0, maxX = plotX1 + 20.0, maxY = specY1},
              fontSizePt = 7.0,
              spec = {
                colorScale = VizScale.Sequential cbCmap,
                minVal = mnDb,
                maxVal = mxDb,
                label = SOME "dB",
                orientation = VizLegend.Vertical
              }
            }
            val () = emit cbN

            (* YIN F0 overlay *)
            val () =
              if #showF0 cfg andalso nSamples > 0 andalso sr > 0 then
                let
                  val (f0LoRaw, f0HiRaw) = #pitchRangeHz cfg
                  val f0Valid =
                    Real.isFinite f0LoRaw andalso Real.isFinite f0HiRaw
                    andalso f0HiRaw > f0LoRaw
                  val f0Lo = if f0Valid then f0LoRaw else 60.0
                  val f0Hi = if f0Valid then f0HiRaw else 350.0
                  val f0MinSafe = Real.max (40.0, f0Lo)
                  val f0MaxSafe = Real.min (Real.fromInt sr * 0.45, Real.max (f0MinSafe + 20.0, f0Hi))
                  val estFrameR = 2.0 * (Real.fromInt sr / f0MinSafe) + 16.0
                  val yinFrameLen =
                    if Real.isFinite estFrameR andalso estFrameR < Real.fromInt maxFftSize then
                      Int.max (1024, nextPow2 (Real.ceil estFrameR))
                    else maxFftSize
                  val yinHop = Int.max (16, #hopLength cfg)
                in
                  if f0Valid andalso f0MinSafe < f0MaxSafe andalso nSamples >= yinFrameLen then
                    let
                      val yin = SpeechFeature.pitchYin {
                        frameLength = yinFrameLen,
                        hopLength = yinHop,
                        fmin = f0MinSafe,
                        fmax = f0MaxSafe,
                        threshold = 0.20
                      } audio
                      val f0s = #f0Hz yin
                      val vds = #voiced yin
                      val nf0 = Vector.length f0s
                      val f0Span = Real.max (1.0, f0Hi - f0Lo)
                      fun collectRuns (i, curRun, runs) =
                        if i >= nf0 then
                          let val runs' = if List.length curRun >= 2 then List.rev curRun :: runs else runs
                          in List.rev runs' end
                        else
                          let
                            val isV = Vector.sub (vds, i)
                            val hz = Vector.sub (f0s, i)
                          in
                            if isV andalso Real.isFinite hz andalso hz >= f0Lo andalso hz <= f0Hi then
                              let
                                val tSec = (Real.fromInt (i * yinHop) + 0.5 * Real.fromInt yinFrameLen) / Real.fromInt sr
                                val x = secToX tSec
                                val u = (hz - f0Lo) / f0Span
                                val y = specY1 - u * specH
                              in
                                collectRuns (i + 1, G.pt (x, y) :: curRun, runs)
                              end
                            else
                              let
                                val runs' = if List.length curRun >= 2 then List.rev curRun :: runs else runs
                              in
                                collectRuns (i + 1, [], runs')
                              end
                          end
                      val runs = collectRuns (0, [], [])
                    in
                      List.app (fn pts =>
                        let
                          val cs = DP.polyline (Vector.fromList pts)
                        in
                          emit (Draw.Stroke {
                            contours = cs,
                            style = {widthPt = 3.0, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                            paint = Draw.Solid (#f0HaloColor th)
                          });
                          emit (Draw.Stroke {
                            contours = cs,
                            style = {widthPt = 1.6, cap = DP.CapRound, join = DP.JoinRound, dash = [], dashOffset = 0.0},
                            paint = Draw.Solid (#f0Color th)
                          })
                        end) runs
                    end
                  else ()
                end
              else ()
            val () = drawBoxFrame (specY0, specY1, NONE)
          in
            ()
          end
        else ()

      (* ---- Tier 3: Praat-style word alignment tier ---- *)
      val () =
        if hasWords then
          let
            val () = drawBoxFrame (wordY0, wordY1, SOME (#tierBg th))
            val () = drawTierLabel (wordY0, wordY1, "Words")
            val tr = valOf transcript
            val trAligned = SpeechTranscript.alignWords tr
            val words = SpeechTranscript.wordTimings trAligned
            fun emitWord (wt : SpeechTranscript.word_timing) =
              if not (Real.isFinite (#startSec wt) andalso Real.isFinite (#endSec wt))
                 orelse #endSec wt <= #startSec wt then ()
              else
                let
                  val x0 = secToX (#startSec wt)
                  val x1 = secToX (#endSec wt)
                in
                  if x1 > x0 + 1.0 then
                    let
                      val p = layoutLabel (book, base, 8.0, true, FontLayout.AlignCenter, #word wt)
                      val cx = 0.5 * (x0 + x1)
                      val cy = 0.5 * (wordY0 + wordY1 - #heightPt p)
                    in
                      emit (Draw.Stroke {
                        contours = DP.polyline (Vector.fromList [G.pt (x0, wordY0), G.pt (x0, wordY1)]),
                        style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                        paint = Draw.Solid (#tierBorder th)
                      });
                      emit (Draw.Stroke {
                        contours = DP.polyline (Vector.fromList [G.pt (x1, wordY0), G.pt (x1, wordY1)]),
                        style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                        paint = Draw.Solid (#tierBorder th)
                      });
                      emit (Draw.Paragraph {origin = G.pt (cx - 0.5 * #widthPt p, cy), paragraph = p, paint = Draw.Solid fg})
                    end
                  else ()
                end
          in
            List.app emitWord words
          end
        else ()

      (* ---- Tier 4: Praat-style phoneme alignment tier ---- *)
      val () =
        if hasPhonemes then
          let
            val () = drawBoxFrame (phonY0, phonY1, SOME (#tierBg th))
            val () = drawTierLabel (phonY0, phonY1, "Phones")
            fun emitPhone (ph : phoneme_span) =
              if not (Real.isFinite (#startSec ph) andalso Real.isFinite (#endSec ph))
                 orelse #endSec ph <= #startSec ph then ()
              else
                let
                  val x0 = secToX (#startSec ph)
                  val x1 = secToX (#endSec ph)
                in
                  if x1 > x0 + 1.0 then
                    let
                      val p = layoutLabel (book, base, 7.8, false, FontLayout.AlignCenter, #label ph)
                      val cx = 0.5 * (x0 + x1)
                      val cy = 0.5 * (phonY0 + phonY1 - #heightPt p)
                    in
                      emit (Draw.Stroke {
                        contours = DP.polyline (Vector.fromList [G.pt (x0, phonY0), G.pt (x0, phonY1)]),
                        style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                        paint = Draw.Solid (#tierBorder th)
                      });
                      emit (Draw.Stroke {
                        contours = DP.polyline (Vector.fromList [G.pt (x1, phonY0), G.pt (x1, phonY1)]),
                        style = {widthPt = 0.7, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                        paint = Draw.Solid (#tierBorder th)
                      });
                      emit (Draw.Paragraph {origin = G.pt (cx - 0.5 * #widthPt p, cy), paragraph = p, paint = Draw.Solid fg})
                    end
                  else ()
                end
          in
            List.app emitPhone phonemes
          end
        else ()

      (* ---- Shared time axis ticks ---- *)
      val () =
        let
          val ticks = VizScale.ticks {
            scale = VizScale.Linear,
            minVal = 0.0,
            maxVal = durSec,
            targetCount = 6,
            availablePt = plotW,
            labelSizePt = 7.6
          }
          val () = emit (Draw.Stroke {
            contours = DP.polyline (Vector.fromList [G.pt (plotX0, axisBottomY), G.pt (plotX1, axisBottomY)]),
            style = {widthPt = 0.8, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
            paint = Draw.Solid (#borderColor base)
          })
          val () = List.app (fn (tk : VizScale.tick) =>
            if #major tk andalso #value tk >= ~1.0e~9 andalso #value tk <= durSec + 1.0e~9 then
              let
                val tx = secToX (#value tk)
                val p = layoutLabel (book, base, 7.4, false, FontLayout.AlignCenter, #label tk ^ " s")
              in
                emit (Draw.Stroke {
                  contours = DP.polyline (Vector.fromList [G.pt (tx, axisBottomY), G.pt (tx, axisBottomY + 3.5)]),
                  style = {widthPt = 0.75, cap = DP.CapButt, join = DP.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                  paint = Draw.Solid (#borderColor base)
                });
                emit (Draw.Paragraph {
                  origin = G.pt (tx - 0.5 * #widthPt p, axisBottomY + 5.0),
                  paragraph = p,
                  paint = Draw.Solid muted
                })
              end
            else ()) ticks
        in
          ()
        end
    in
      {
        widthPt = w,
        heightPt = h,
        background = SOME bg,
        root = Draw.Group (titleNodes @ List.rev (!nodesAcc))
      }
    end

  fun speechToPanel (cfg : speech_config) input : VizFigure.panel =
    let
      val baseW = if Real.isFinite (#widthPt cfg) andalso #widthPt cfg > 0.0 then #widthPt cfg else 520.0
    in
      VizFigure.makePanel {
        sizePt = (baseW, 260.0),
        render = fn book => fn {nextTag, overrideSizePt, ...} =>
          let
            val effW =
              case overrideSizePt of
                SOME (ow, _) => if Real.isFinite ow andalso ow > 0.0 then ow else baseW
              | NONE => baseW
            val cfg' : speech_config = {
              book = book,
              theme = #theme cfg,
              widthPt = effW,
              title = #title cfg,
              showWaveform = #showWaveform cfg,
              showSpectrogram = #showSpectrogram cfg,
              showF0 = #showF0 cfg,
              showVad = #showVad cfg,
              nFft = #nFft cfg,
              hopLength = #hopLength cfg,
              nMels = #nMels cfg,
              fminHz = #fminHz cfg,
              fmaxHz = #fmaxHz cfg,
              melScale = #melScale cfg,
              pitchRangeHz = #pitchRangeHz cfg,
              vadOptions = #vadOptions cfg
            }
          in
            {
              scene = speechToDraw cfg' input,
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end
end
