(* Publication-grade multi-series scientific chart demonstrating lib/svg as a
   plotting-library backend:
     - Okabe-Ito colorblind-safe palette (ColorPalette.okabeIto)
     - Oklch confidence-band gradient (ColorPalette.mix ColorPalette.InterpOklch)
     - WCAG contrast-checked annotation badges (Color.bestTextColor)
     - Smooth Catmull-Rom splines (SvgPath.catmullRom) + scatter circle markers
     - SVG 2 context-stroke bidirectional axis arrowheads (SvgStyle.ContextStroke)
     - Vector-effect non-scaling-stroke on a scaled data-coordinate group
     - Paint-order haloed labels (SvgBuild.paintOrder [StepStroke, StepFill])
     - Pure defs_builder clip-path, gradient, and marker management
     - Exact analytical bounds, SVG 2 validation, deterministic .svgz round-trip,
       and strict SVG 1.1 export. *)
structure SvgChartExample =
struct
  val canvasW = 640.0
  val canvasH = 400.0
  val plotX = 72.0
  val plotY = 54.0
  val plotW = 516.0
  val plotH = 276.0
  val xMax = 10.0
  val yMax = 100.0
  val sx = plotW / xMax
  val sy = plotH / yMax

  (* Map data coordinates (x in [0, 10], y in [0, 100]) to pixel coordinates. *)
  fun toPixel (x : real, y : real) : Geom2d.point =
    Geom2d.pt (plotX + x * sx, plotY + plotH - y * sy)

  val seriesAData : (real * real) list =
    [(0.5, 22.0), (2.0, 38.0), (3.5, 56.0), (5.0, 69.0),
     (6.5, 78.0), (8.0, 84.0), (9.5, 89.0)]

  val seriesBData : (real * real) list =
    [(0.5, 16.0), (2.0, 29.0), (3.5, 41.0), (5.0, 52.0),
     (6.5, 58.0), (8.0, 66.0), (9.5, 71.0)]

  val seriesABandDelta : real = 9.0

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("chart example failed: " ^ msg)

  fun fmt2 (r : real) : string = SvgNum.formatWith 2 r

  fun formatBBox (bb : Geom2d.bbox) : string =
    case bb of
      Geom2d.EmptyBox => "empty"
    | Geom2d.Box b =>
        "[" ^ fmt2 (#minX b) ^ ", " ^ fmt2 (#minY b) ^ "]..[" ^
        fmt2 (#maxX b) ^ ", " ^ fmt2 (#maxY b) ^ "]"

  fun snippet (n : int) (s : string) : string =
    if String.size s <= n then s else String.substring (s, 0, n) ^ "..."

  fun isGzipBytes (v : Word8Vector.vector) : bool =
    Word8Vector.length v >= 2
    andalso Word8Vector.sub (v, 0) = 0wx1F
    andalso Word8Vector.sub (v, 1) = 0wx8B

  fun bytesEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else loop (i + 1)
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun buildChart () :
      {doc : Svg.document, contrastA : real, contrastB : real,
       bandTopHex : string, bandBotHex : string} =
    let
      val colA = Vector.sub (ColorPalette.okabeIto, 4)
      val colB = Vector.sub (ColorPalette.okabeIto, 5)
      val colAxis = Color.fromRgb8 (30, 41, 59)
      val colGrid = Color.fromRgb8 (226, 232, 240)
      val colBg = Color.fromRgb8 (252, 253, 255)
      val colText = Color.fromRgb8 (15, 23, 42)
      val colMuted = Color.fromRgb8 (71, 85, 105)

      (* Perceptually uniform Oklch tint ramp for the Series A confidence band. *)
      val bandTop =
        Color.withAlpha 0.34
          (ColorPalette.mix ColorPalette.InterpOklch 0.35 (colA, Color.white))
      val bandMid =
        Color.withAlpha 0.20
          (ColorPalette.mix ColorPalette.InterpOklch 0.62 (colA, Color.white))
      val bandBot =
        Color.withAlpha 0.06
          (ColorPalette.mix ColorPalette.InterpOklch 0.88 (colA, Color.white))

      (* Contrast-checked badge text colors using WCAG 2.1 bestTextColor. *)
      val badgeTextA = Color.bestTextColor colA
      val badgeTextB = Color.bestTextColor colB
      val contrastA = Color.contrastRatio (badgeTextA, colA)
      val contrastB = Color.contrastRatio (badgeTextB, colB)

      (* Register reusable <defs> entries with collision-free IDs. *)
      val (clipId, d1) =
        SvgBuild.addClipRect
          {x = plotX, y = plotY, width = plotW, height = plotH}
          SvgBuild.emptyDefs
      val (bandPaint, d2) =
        SvgBuild.addLinearGradient
          {x1 = 0.0, y1 = 0.0, x2 = 0.0, y2 = 1.0,
           stops = [(0.0, bandTop), (0.55, bandMid), (1.0, bandBot)]}
          d1
      val (arrowId, d3) =
        SvgBuild.addArrowMarker
          {size = 7.0, paint = SvgStyle.ContextStroke, bidirectional = true}
          d2

      (* Horizontal gridlines and Y-axis ticks at 0, 25, 50, 75, 100. *)
      val yTicks : real list = [0.0, 25.0, 50.0, 75.0, 100.0]
      val gridNodes =
        List.map (fn yv =>
          let val py = plotY + plotH - yv * sy
          in
            SvgBuild.g [] [
              SvgBuild.line
                [SvgBuild.strokeColor colGrid, SvgBuild.strokeWidth 1.0,
                 SvgBuild.dash [4.0, 3.0]]
                {x1 = plotX, y1 = py, x2 = plotX + plotW, y2 = py},
              SvgBuild.text
                [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                 SvgBuild.fontSize 11.0, SvgBuild.anchorEnd, SvgBuild.baselineMiddle]
                {x = plotX - 10.0, y = py}
                (SvgNum.formatWith 0 yv)
            ]
          end) yTicks

      val xTicks : real list = [0.0, 2.0, 4.0, 6.0, 8.0, 10.0]
      val xTickNodes =
        List.map (fn xv =>
          let val px = plotX + xv * sx
          in
            SvgBuild.g [] [
              SvgBuild.line
                [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.0]
                {x1 = px, y1 = plotY + plotH, x2 = px, y2 = plotY + plotH + 5.0},
              SvgBuild.text
                [SvgBuild.fillColor colMuted, SvgBuild.fontFamily "sans-serif",
                 SvgBuild.fontSize 11.0, SvgBuild.anchorMiddle]
                {x = px, y = plotY + plotH + 19.0}
                (SvgNum.formatWith 0 xv)
            ]
          end) xTicks

      (* Data-space geometry inside a scaled group with non-scaling-stroke. *)
      val ptsAData = List.map Geom2d.pt seriesAData
      val ptsBData = List.map Geom2d.pt seriesBData
      val upperEnv =
        List.map (fn (x, y) => Geom2d.pt (x, y + seriesABandDelta)) seriesAData
      val lowerEnv =
        List.rev (List.map (fn (x, y) => Geom2d.pt (x, y - seriesABandDelta)) seriesAData)
      val bandPath = SvgPath.ofPolygon (upperEnv @ lowerEnv)
      val curveA = SvgPath.catmullRom {tension = 0.0, closed = false} ptsAData
      val curveB = SvgPath.catmullRom {tension = 0.0, closed = false} ptsBData

      val scaledDataGroup =
        SvgBuild.g [SvgBuild.id "plot-clip", SvgBuild.clipPath clipId] [
          SvgBuild.g
            [SvgBuild.id "data-space",
             SvgBuild.translate (plotX, plotY + plotH),
             SvgBuild.scale (sx, ~sy),
             SvgBuild.nonScalingStroke]
            [SvgBuild.path
               [SvgBuild.id "series-a-band", SvgBuild.fill bandPaint,
                SvgBuild.stroke SvgStyle.PaintNone]
               bandPath,
             SvgBuild.path
               [SvgBuild.id "series-a-curve", SvgBuild.noFill,
                SvgBuild.strokeColor colA, SvgBuild.strokeWidth 2.5,
                SvgBuild.linecap SvgStyle.RoundCap,
                SvgBuild.linejoin SvgStyle.RoundJoin,
                SvgBuild.nonScalingStroke]
               curveA,
             SvgBuild.path
               [SvgBuild.id "series-b-curve", SvgBuild.noFill,
                SvgBuild.strokeColor colB, SvgBuild.strokeWidth 2.5,
                SvgBuild.linecap SvgStyle.RoundCap,
                SvgBuild.linejoin SvgStyle.RoundJoin,
                SvgBuild.dash [7.0, 4.0],
                SvgBuild.nonScalingStroke]
               curveB]
        ]

      (* Pixel-space scatter circle markers so circles remain geometrically round. *)
      fun mkMarkers (col : Color.t, seriesName : string, pts : (real * real) list) =
        SvgBuild.g [SvgBuild.data ("series", seriesName)]
          (List.map (fn (x, y) =>
            let val p = toPixel (x, y)
            in
              SvgBuild.circle
                [SvgBuild.fillColor col, SvgBuild.strokeColor Color.white,
                 SvgBuild.strokeWidth 1.5]
                {cx = #x p, cy = #y p, r = 4.2}
            end) pts)

      (* Haloed direct curve labels using SVG 2 paint-order: stroke fill. *)
      fun haloLabel (x : real, y : real, col : Color.t, label : string) =
        SvgBuild.text
          [SvgBuild.fillColor col, SvgBuild.strokeColor Color.white,
           SvgBuild.strokeWidth 3.5, SvgBuild.linejoin SvgStyle.RoundJoin,
           SvgBuild.paintOrder [SvgStyle.StepStroke, SvgStyle.StepFill],
           SvgBuild.fontFamily "sans-serif", SvgBuild.fontSize 11.5,
           SvgBuild.fontWeight "bold", SvgBuild.anchorEnd]
          {x = x, y = y}
          label

      (* Contrast-checked peak annotation pill badge. *)
      fun contrastBadge (x : real, y : real, bg : Color.t, fg : Color.t, label : string) =
        SvgBuild.g [] [
          SvgBuild.roundedRect
            [SvgBuild.fillColor bg, SvgBuild.strokeColor Color.white,
             SvgBuild.strokeWidth 1.2]
            {x = x, y = y, width = 94.0, height = 22.0, rx = 5.0, ry = 5.0},
          SvgBuild.text
            [SvgBuild.fillColor fg, SvgBuild.fontFamily "sans-serif",
             SvgBuild.fontSize 10.5, SvgBuild.fontWeight "bold",
             SvgBuild.anchorMiddle, SvgBuild.baselineMiddle]
            {x = x + 47.0, y = y + 11.5}
            label
        ]

      (* Bidirectional context-stroke axes. *)
      val axesGroup =
        SvgBuild.g [SvgBuild.id "axes"] [
          SvgBuild.line
            [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.6,
             SvgBuild.markerStart arrowId, SvgBuild.markerEnd arrowId]
            {x1 = plotX, y1 = plotY + plotH, x2 = plotX + plotW, y2 = plotY + plotH},
          SvgBuild.line
            [SvgBuild.strokeColor colAxis, SvgBuild.strokeWidth 1.6,
             SvgBuild.markerStart arrowId, SvgBuild.markerEnd arrowId]
            {x1 = plotX, y1 = plotY + plotH, x2 = plotX, y2 = plotY}
        ]

      val peakA = toPixel (9.5, 89.0)
      val peakB = toPixel (9.5, 71.0)

      val body = [
        SvgBuild.title "Multi-Series Sensor Response (Okabe-Ito, Oklch Band)",
        SvgBuild.desc "Publication scientific chart comparing Model A (with 95% Oklch confidence band) and Baseline B.",
        SvgBuild.rect [SvgBuild.fillColor colBg]
          {x = 0.0, y = 0.0, width = canvasW, height = canvasH},
        SvgBuild.text
          [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
           SvgBuild.fontSize 16.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
          {x = canvasW * 0.5, y = 28.0}
          "Multi-Series Sensor Response (Okabe-Ito + Oklch)",
        SvgBuild.g [SvgBuild.id "grid"] gridNodes,
        scaledDataGroup,
        axesGroup,
        SvgBuild.g [SvgBuild.id "x-ticks"] xTickNodes,
        mkMarkers (colA, "model-a", seriesAData),
        mkMarkers (colB, "baseline-b", seriesBData),
        haloLabel (#x peakA - 10.0, #y peakA - 12.0, colA, "Model A (95% band)"),
        haloLabel (#x peakB - 10.0, #y peakB + 18.0, colB, "Baseline B"),
        contrastBadge (86.0, 66.0, colA, badgeTextA, "Peak A: 89%"),
        contrastBadge (190.0, 66.0, colB, badgeTextB, "Peak B: 71%"),
        SvgBuild.text
          [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
           SvgBuild.fontSize 12.0, SvgBuild.anchorMiddle]
          {x = plotX + plotW * 0.5, y = canvasH - 16.0}
          "Elapsed Time (s)",
        SvgBuild.text
          [SvgBuild.fillColor colText, SvgBuild.fontFamily "sans-serif",
           SvgBuild.fontSize 12.0, SvgBuild.anchorMiddle,
           SvgBuild.rotateAround (~90.0, 22.0, plotY + plotH * 0.5)]
          {x = 22.0, y = plotY + plotH * 0.5}
          "Throughput (%)"
      ]

      val chartDoc =
        SvgBuild.buildDoc
          {width = SOME canvasW, height = SOME canvasH,
           viewBox = {minX = 0.0, minY = 0.0, width = canvasW, height = canvasH}}
          d3
          body
    in
      {doc = chartDoc, contrastA = contrastA, contrastB = contrastB,
       bandTopHex = Color.toHex bandTop, bandBotHex = Color.toHex bandBot}
    end

  fun main () =
    let
      val {doc, contrastA, contrastB, bandTopHex, bandBotHex} = buildChart ()
      val () = need (contrastA >= 4.5, "Model A badge contrast below WCAG AA")
      val () = need (contrastB >= 4.5, "Baseline B badge contrast below WCAG AA")

      val validSvg2 = SvgValidate.isValid Svg.Svg2 doc
      val diagsSvg2 = SvgValidate.validate Svg.Svg2 doc
      val () = need (validSvg2 andalso List.null diagsSvg2, "SVG 2 validation failed")

      val bb = SvgEdit.bounds doc
      val () =
        case bb of
          Geom2d.EmptyBox => need (false, "expected non-empty chart bounds")
        | Geom2d.Box b =>
            need (Real.abs (#minX b) < 1.0e~6 andalso Real.abs (#maxX b - canvasW) < 1.0e~6,
                  "unexpected chart x-bounds")

      (* SVG 2 serialization + round-trip. *)
      val svg2Cfg : Svg.write_config = {
        profile = Svg.Svg2,
        precision = 2,
        writeXmlDecl = false,
        pretty = false,
        prettyWidth = 80,
        compactPaths = false,
        gzipLevel = #gzipLevel Svg.defaultWriteConfig
      }
      val svg2Text = Svg.write svg2Cfg doc
      val reparsedSvg2 = Svg.parse svg2Text
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvg2, "reparsed SVG 2 invalid")

      (* Deterministic .svgz round-trip. *)
      val svgz1 = Svg.toSvgz svg2Cfg doc
      val svgz2 = Svg.toSvgz svg2Cfg doc
      val () = need (isGzipBytes svgz1, "toSvgz output lacks GZIP magic")
      val () = need (bytesEqual (svgz1, svgz2), "toSvgz not byte-deterministic")
      val reparsedSvgz = Svg.parseBytes Svg.defaultParseConfig svgz1
      val () = need (SvgValidate.isValid Svg.Svg2 reparsedSvgz, "reparsed .svgz invalid")

      (* Strict SVG 1.1 export. *)
      val svg11Cfg : Svg.write_config = {
        profile = Svg.Svg1_1,
        precision = 2,
        writeXmlDecl = true,
        pretty = false,
        prettyWidth = 80,
        compactPaths = false,
        gzipLevel = #gzipLevel Svg.defaultWriteConfig
      }
      val svg11Text = Svg.write svg11Cfg doc
      val reparsedSvg11 = Svg.parse svg11Text
      val () = need (#profile reparsedSvg11 = Svg.Svg1_1, "SVG 1.1 export missing version=1.1")
      val () = need (String.isSubstring "stop-opacity=" svg11Text,
                     "SVG 1.1 export did not split translucent stop alpha")
    in
      print "SVG Publication Chart Example\n";
      print ("  oklch-band: " ^ bandTopHex ^ " -> " ^ bandBotHex ^ "\n");
      print ("  wcag-contrast: model-a=" ^ fmt2 contrastA ^ ":1 baseline-b=" ^ fmt2 contrastB ^ ":1\n");
      print ("  bounds: " ^ formatBBox bb ^ "\n");
      print ("  svg2-valid: " ^ Bool.toString validSvg2 ^
             " (diagnostics=" ^ Int.toString (List.length diagsSvg2) ^ ")\n");
      print ("  svg2-bytes: " ^ Int.toString (String.size svg2Text) ^ "\n");
      print ("  svgz-bytes: " ^ Int.toString (Word8Vector.length svgz1) ^
             " (deterministic=" ^ Bool.toString (bytesEqual (svgz1, svgz2)) ^ ")\n");
      print ("  svg11-bytes: " ^ Int.toString (String.size svg11Text) ^
             " (profile=1.1)\n");
      print ("  svg2-snippet: " ^ snippet 180 svg2Text ^ "\n");
      print ("  svg11-snippet: " ^ snippet 180 svg11Text ^ "\n")
    end
end

val () = SvgChartExample.main ()
