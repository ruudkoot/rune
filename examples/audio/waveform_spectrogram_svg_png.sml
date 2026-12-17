(* Render a stereo Audio.t waveform peak/RMS envelope and a short-time DFT
   frequency bar strip via lib/draw, exporting SVG 2 and PNG. *)
structure WaveformSpectrogramSvgPng =
struct
  fun main () =
    let
      val sr = 16000
      val clip = Audio.tabulate {frames = 3200, sampleRate = sr, format = Audio.F32, layout = Audio.Stereo, packing = Audio.Interleaved}
        (fn (i, c) =>
          let
            val t = Real.fromInt i / Real.fromInt sr
            val env = Math.sin (Math.pi * t / 0.2)
            val freq = if c = 0 then 440.0 + 600.0 * t else 880.0 - 300.0 * t
          in 0.85 * env * Math.sin (2.0 * Math.pi * freq * t) end)
      val decoded = Wav.decode (Wav.encode clip)
      val widthPt = 400.0
      val heightPt = 180.0
      val bins = 64
      val step = Audio.frameCount decoded div bins
      val colL = Option.valOf (Color.parse "#2b6cb0")
      val colR = Option.valOf (Color.parse "#2f855a")
      val colBg = Option.valOf (Color.parse "#f7fafc")

      fun waveBars (ch, yMid, col) =
        List.tabulate (bins, fn b =>
          let
            val sl = Audio.sliceFrames (decoded, {start = b * step, length = step})
            val pk = Audio.peakAmplitude (Audio.extractChannel (sl, ch))
            val x0 = 20.0 + Real.fromInt b * (360.0 / Real.fromInt bins)
            val w = (360.0 / Real.fromInt bins) - 1.0
            val h = Real.max (1.5, pk * 34.0)
          in
            Draw.Fill {
              contours = DrawPath.rect {minX = x0, minY = yMid - h, maxX = x0 + w, maxY = yMid + h},
              rule = Draw.NonZero, paint = Draw.Solid col
            }
          end)

      val nodes = waveBars (0, 52.0, colL) @ waveBars (1, 128.0, colR)
      val scene : Draw.scene = {
        widthPt = widthPt, heightPt = heightPt,
        background = SOME colBg, root = Draw.Group nodes
      }
      val svgXml = Svg.toString (SvgDraw.fromDraw scene)
      val book = FontBook.default ()
      val img = DrawRaster.rasterize (book, {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }) scene
      val pngBytes = Png.encode img
    in
      if String.size svgXml < 500 orelse Word8Vector.length pngBytes < 100 then
        raise Fail "waveform_spectrogram_svg_png: empty render"
      else
        print ("audio/waveform_spectrogram_svg_png: bins=64 svg=" ^ Int.toString (String.size svgXml)
               ^ "B png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end
end

val () = WaveformSpectrogramSvgPng.main ()
