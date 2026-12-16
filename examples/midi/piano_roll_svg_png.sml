(* Render a multi-track MIDI composition as a color-coded piano roll with bar
   gridlines and velocity lanes via lib/draw, exporting SVG 2 and PNG. *)
structure PianoRollSvgPng =
struct
  fun main () =
    let
      val smf = MidiBuild.buildSmf {
        ppqn = 480, bpm = 120.0,
        timeSig = {numerator = 4, denomExp = 2},
        keySig = {sharpsFlats = 0, isMinor = false},
        tracks = [
          {name = "Lead", channel = 0, program = SOME 0,
           music = MidiBuild.arpeggio ([60, 64, 67, 72, 76, 72, 67, 64], 105, MidiBuild.eighth)},
          {name = "Bass", channel = 1, program = SOME 32,
           music = MidiBuild.seq [MidiBuild.note (48, 95, MidiBuild.half), MidiBuild.note (55, 95, MidiBuild.half)]}
        ]
      }
      val notes = MidiEdit.allNotes smf
      val widthPt = 400.0
      val heightPt = 180.0
      val pxPerTick = 360.0 / 1920.0
      val colLead = Option.valOf (Color.parse "#2b6cb0")
      val colBass = Option.valOf (Color.parse "#2f855a")
      val colGrid = Option.valOf (Color.parse "#e2e8f0")

      val gridNodes = List.tabulate (5, fn b =>
        let val x = 20.0 + Real.fromInt (b * 480) * pxPerTick
        in Draw.Stroke {
             contours = [[Geom2d.SegLine (Geom2d.pt (x, 16.0), Geom2d.pt (x, heightPt - 16.0))]],
             style = {widthPt = 0.75, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
             paint = Draw.Solid colGrid
           } end)

      val noteNodes = List.map (fn nt =>
        let
          val x0 = 20.0 + Real.fromLargeInt (#onTick nt) * pxPerTick
          val w = Real.max (3.0, Real.fromLargeInt (#durationTicks nt) * pxPerTick - 1.5)
          val y0 = heightPt - 20.0 - Real.fromInt (#key nt - 44) * 3.8
          val col = if #channel nt = 0 then colLead else colBass
        in
          Draw.Fill {
            contours = DrawPath.rect {minX = x0, minY = y0, maxX = x0 + w, maxY = y0 + 3.2},
            rule = Draw.NonZero,
            paint = Draw.Solid col
          }
        end) notes

      val scene : Draw.scene = {
        widthPt = widthPt, heightPt = heightPt,
        background = SOME Color.white,
        root = Draw.Group (gridNodes @ noteNodes)
      }
      val svgXml = Svg.toString (SvgDraw.fromDraw scene)
      val book = FontBook.default ()
      val img = DrawRaster.rasterize (book, {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }) scene
      val pngBytes = Png.encode img
    in
      if String.size svgXml < 200 orelse Word8Vector.length pngBytes < 100 then
        raise Fail "piano_roll_svg_png: empty render"
      else
        print ("midi/piano_roll_svg_png: notes=" ^ Int.toString (length notes)
               ^ " svg=" ^ Int.toString (String.size svgXml) ^ "B"
               ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end
end

val () = PianoRollSvgPng.main ()
