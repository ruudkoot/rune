(* Multi-panel publication figure composer demonstrating:
     - Two independent sub-figures that both define colliding id="clip-1",
       id="grad-1", and id="title-box" with #title-box <style> selectors
     - Collision verification on a naive merge via SvgValidate.validate
     - Collision-free ID and CSS selector namespacing via
       SvgEdit.prefixIds "panelA_" and SvgEdit.prefixIds "panelB_"
     - Side-by-side 2-up publication grid layout with a shared legend
     - Zero duplicate/dangling ID verification (SvgValidate.isValid Svg.Svg2)
       and Svg.parse (Svg.toString composed) round-trip check. *)
structure SvgComposeExample =
struct
  val panelW = 290.0
  val panelH = 196.0
  val gridW = 640.0
  val gridH = 304.0

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("compose example failed: " ^ msg)

  fun fmt2 (r : real) : string = SvgNum.formatWith 2 r

  fun formatBBox (bb : Geom2d.bbox) : string =
    case bb of
      Geom2d.EmptyBox => "empty"
    | Geom2d.Box b =>
        "[" ^ fmt2 (#minX b) ^ ", " ^ fmt2 (#minY b) ^ "]..[" ^
        fmt2 (#maxX b) ^ ", " ^ fmt2 (#maxY b) ^ "]"

  (* Build an independent self-contained sub-figure. Every call starts from
     SvgBuild.emptyDefs so both panels independently mint "clip-1" and "grad-1"
     and both style an element with id="title-box" via #title-box in <style>. *)
  fun buildPanel
        (heading : string, bannerBg : string, seriesCol : Color.t,
         samples : (real * real) list) : Svg.document =
    let
      val plotX = 24.0
      val plotY = 44.0
      val plotW = 242.0
      val plotH = 132.0

      val gradTop = Color.withAlpha 0.42 seriesCol
      val gradBot = Color.withAlpha 0.05 (ColorPalette.mix ColorPalette.InterpOklch 0.75 (seriesCol, Color.white))

      val (clipId, d1) =
        SvgBuild.addClipRect
          {x = plotX, y = plotY, width = plotW, height = plotH}
          SvgBuild.emptyDefs
      val (gradPaint, d2) =
        SvgBuild.addLinearGradient
          {x1 = 0.0, y1 = 0.0, x2 = 0.0, y2 = 1.0,
           stops = [(0.0, gradTop), (1.0, gradBot)]}
          d1
      val () = need (clipId = "clip-1", "expected panel defs_builder to mint clip-1")

      fun mapPt (u : real, v : real) : Geom2d.point =
        Geom2d.pt (plotX + u * plotW, plotY + plotH - v * plotH)

      val curvePts = List.map mapPt samples
      val curvePath = SvgPath.catmullRom {tension = 0.0, closed = false} curvePts
      val areaPts =
        curvePts @ [Geom2d.pt (plotX + plotW, plotY + plotH),
                    Geom2d.pt (plotX, plotY + plotH)]
      val areaPath = SvgPath.ofPolygon areaPts

      val panelCss =
        "#title-box { fill: " ^ bannerBg ^ "; stroke: " ^ Color.toHex seriesCol ^ "; stroke-width: 1.5px; }"

      val borderCol = Color.fromRgb8 (203, 213, 225)
      val inkCol = Color.fromRgb8 (15, 23, 42)
      val dots =
        List.map (fn p =>
          SvgBuild.circle
            [SvgBuild.fillColor seriesCol, SvgBuild.strokeColor Color.white,
             SvgBuild.strokeWidth 1.2]
            {cx = #x p, cy = #y p, r = 3.2}) curvePts

      val body = [
        SvgBuild.styleSheet panelCss,
        SvgBuild.roundedRect
          [SvgBuild.fillColor Color.white, SvgBuild.strokeColor borderCol,
           SvgBuild.strokeWidth 1.2]
          {x = 0.0, y = 0.0, width = panelW, height = panelH, rx = 8.0, ry = 8.0},
        SvgBuild.roundedRect
          [SvgBuild.id "title-box"]
          {x = 12.0, y = 10.0, width = panelW - 24.0, height = 24.0, rx = 4.0, ry = 4.0},
        SvgBuild.text
          [SvgBuild.fillColor inkCol, SvgBuild.fontFamily "sans-serif",
           SvgBuild.fontSize 11.5, SvgBuild.fontWeight "bold", SvgBuild.anchorStart]
          {x = 22.0, y = 26.0}
          heading,
        SvgBuild.g [SvgBuild.clipPath clipId] [
          SvgBuild.path [SvgBuild.fill gradPaint, SvgBuild.stroke SvgStyle.PaintNone] areaPath,
          SvgBuild.path
            [SvgBuild.noFill, SvgBuild.strokeColor seriesCol,
             SvgBuild.strokeWidth 2.2, SvgBuild.linecap SvgStyle.RoundCap]
            curvePath
        ],
        SvgBuild.g [] dots,
        SvgBuild.rect
          [SvgBuild.noFill, SvgBuild.strokeColor borderCol, SvgBuild.strokeWidth 1.0]
          {x = plotX, y = plotY, width = plotW, height = plotH}
      ]
    in
      SvgBuild.buildDoc
        {width = SOME panelW, height = SOME panelH,
         viewBox = {minX = 0.0, minY = 0.0, width = panelW, height = panelH}}
        d2
        body
    end

  fun main () =
    let
      val colA = Vector.sub (ColorPalette.okabeIto, 4)
      val colB = Vector.sub (ColorPalette.okabeIto, 5)
      val bgCol = Color.fromRgb8 (248, 250, 252)
      val inkCol = Color.fromRgb8 (15, 23, 42)
      val borderCol = Color.fromRgb8 (203, 213, 225)

      val samplesA =
        [(0.0, 0.20), (0.2, 0.42), (0.4, 0.58), (0.6, 0.72), (0.8, 0.84), (1.0, 0.91)]
      val samplesB =
        [(0.0, 0.86), (0.2, 0.68), (0.4, 0.52), (0.6, 0.44), (0.8, 0.34), (1.0, 0.25)]

      val panelA = buildPanel ("(a) Throughput Scaling", "#e0f2fe", colA, samplesA)
      val panelB = buildPanel ("(b) Tail Latency Reduction", "#ffedd5", colB, samplesB)

      (* Confirm both independent panels share colliding IDs before prefixing. *)
      val naiveMerge =
        SvgBuild.doc {width = gridW, height = gridH} [
          SvgBuild.g [SvgBuild.translate (20.0, 48.0)] (#children (#root panelA)),
          SvgBuild.g [SvgBuild.translate (330.0, 48.0)] (#children (#root panelB))
        ]
      val naiveDiags = SvgValidate.validate Svg.Svg2 naiveMerge
      val () = need (not (SvgValidate.isValid Svg.Svg2 naiveMerge),
                     "expected naive unprefixed merge to fail duplicate-ID validation")

      (* Namespace both sub-figures collision-free via SvgEdit.prefixIds. *)
      val prefixedA = SvgEdit.prefixIds "panelA_" panelA
      val prefixedB = SvgEdit.prefixIds "panelB_" panelB

      val sharedLegend =
        SvgBuild.g [SvgBuild.id "shared-legend", SvgBuild.translate (150.0, 260.0)] [
          SvgBuild.roundedRect
            [SvgBuild.fillColor Color.white, SvgBuild.strokeColor borderCol,
             SvgBuild.strokeWidth 1.0]
            {x = 0.0, y = 0.0, width = 340.0, height = 28.0, rx = 6.0, ry = 6.0},
          SvgBuild.rect [SvgBuild.fillColor colA]
            {x = 16.0, y = 9.0, width = 16.0, height = 10.0},
          SvgBuild.text
            [SvgBuild.fillColor inkCol, SvgBuild.fontFamily "sans-serif",
             SvgBuild.fontSize 11.0, SvgBuild.anchorStart]
            {x = 38.0, y = 18.0}
            "Panel A: Throughput",
          SvgBuild.rect [SvgBuild.fillColor colB]
            {x = 186.0, y = 9.0, width = 16.0, height = 10.0},
          SvgBuild.text
            [SvgBuild.fillColor inkCol, SvgBuild.fontFamily "sans-serif",
             SvgBuild.fontSize 11.0, SvgBuild.anchorStart]
            {x = 208.0, y = 18.0}
            "Panel B: Tail Latency"
        ]

      val composed =
        SvgBuild.doc {width = gridW, height = gridH} [
          SvgBuild.title "Two-Panel Publication Figure",
          SvgBuild.desc "Side-by-side 2-up composition with collision-free prefixed IDs and shared legend.",
          SvgBuild.rect [SvgBuild.fillColor bgCol]
            {x = 0.0, y = 0.0, width = gridW, height = gridH},
          SvgBuild.text
            [SvgBuild.fillColor inkCol, SvgBuild.fontFamily "sans-serif",
             SvgBuild.fontSize 15.0, SvgBuild.fontWeight "bold", SvgBuild.anchorMiddle]
            {x = gridW * 0.5, y = 28.0}
            "Figure 1: Collision-Free 2-Up Performance Comparison",
          SvgBuild.g [SvgBuild.id "slot-a", SvgBuild.translate (20.0, 48.0)]
            (#children (#root prefixedA)),
          SvgBuild.g [SvgBuild.id "slot-b", SvgBuild.translate (330.0, 48.0)]
            (#children (#root prefixedB)),
          sharedLegend
        ]

      val valid = SvgValidate.isValid Svg.Svg2 composed
      val diags = SvgValidate.validate Svg.Svg2 composed
      val () = need (valid andalso List.null diags, "composed figure failed SVG 2 validation")

      (* Verify all six prefixed IDs exist and unprefixed colliding IDs are absent. *)
      val expectedIds =
        ["panelA_clip-1", "panelA_grad-1", "panelA_title-box",
         "panelB_clip-1", "panelB_grad-1", "panelB_title-box"]
      val () =
        List.app (fn tid =>
          need (Option.isSome (SvgEdit.findById (composed, tid)),
                "missing prefixed ID " ^ tid)) expectedIds
      val () =
        List.app (fn tid =>
          need (not (Option.isSome (SvgEdit.findById (composed, tid))),
                "unexpected unprefixed ID " ^ tid)) ["clip-1", "grad-1", "title-box"]

      val composedText = Svg.toString composed
      val () = need (String.isSubstring "#panelA_title-box" composedText,
                     "panelA CSS #title-box selector was not prefixed")
      val () = need (String.isSubstring "#panelB_title-box" composedText,
                     "panelB CSS #title-box selector was not prefixed")

      val reparsed = Svg.parse composedText
      val () = need (SvgValidate.isValid Svg.Svg2 reparsed, "reparsed composed figure invalid")
      val bb = SvgEdit.bounds composed
    in
      print "SVG Multi-Panel Composer Example\n";
      print ("  naive-merge-diagnostics: " ^ Int.toString (List.length naiveDiags) ^ "\n");
      print ("  composed-valid: " ^ Bool.toString valid ^
             " (diagnostics=" ^ Int.toString (List.length diags) ^ ")\n");
      print ("  prefixed-ids-verified: " ^ Int.toString (List.length expectedIds) ^ "\n");
      print ("  bounds: " ^ formatBBox bb ^ "\n");
      print ("  composed-bytes: " ^ Int.toString (String.size composedText) ^ "\n");
      print (composedText ^ "\n")
    end
end

val () = SvgComposeExample.main ()
