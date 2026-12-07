(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* M8 tests for SvgBuild: composable left-to-right mod_fn modifiers, transform
   composition, class deduplication, URL ref normalization, invalid hex errors,
   concise document/container/shape/text/paint-server constructors, and pure
   collision-free defs_builder ID minting. *)
structure SvgBuildTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesSvgCode (want : string) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Svg.SvgError {code, ...} => code = want

  fun testModifiersAndOrder () =
    let
      val c =
        List.foldl (fn (m, acc) => m acc) Svg.emptyCommon [
          SvgBuild.id "first",
          SvgBuild.id "second",
          SvgBuild.cls "series",
          SvgBuild.cls "series",
          SvgBuild.classes ["highlight", "series", "active"],
          SvgBuild.fillHex "#112233",
          SvgBuild.fillOpacity 0.6,
          SvgBuild.fillRule SvgStyle.EvenOdd,
          SvgBuild.strokeHex "rgb(255 0 0)",
          SvgBuild.strokeWidth 2.5,
          SvgBuild.strokeOpacity 0.8,
          SvgBuild.linecap SvgStyle.RoundCap,
          SvgBuild.linejoin SvgStyle.Bevel,
          SvgBuild.dash [6.0, 3.0],
          SvgBuild.dashOffset 1.5,
          SvgBuild.opacity 0.9,
          SvgBuild.paintOrder [SvgStyle.StepStroke, SvgStyle.StepFill, SvgStyle.StepMarkers],
          SvgBuild.nonScalingStroke,
          SvgBuild.fontFamily "Inter, sans-serif",
          SvgBuild.fontSize 13.0,
          SvgBuild.fontWeight "600",
          SvgBuild.anchorMiddle,
          SvgBuild.baselineCentral,
          SvgBuild.ariaLabel "Series A",
          SvgBuild.role "graphics-symbol",
          SvgBuild.data ("idx", "1"),
          SvgBuild.data ("data-idx", "2"),
          SvgBuild.rawAttr ("shape-rendering", "crispEdges")
        ]
      val st = #style c
    in
      check ("later id overrides earlier id", #id c = SOME "second");
      check ("cls/classes deduplicate in order", #classes c = ["series", "highlight", "active"]);
      check ("fillHex sets PaintColor",
             case #fill st of SOME (SvgStyle.PaintColor col) => Color.toHex col = "#112233" | _ => false);
      check ("fillOpacity & fillRule",
             Option.map (fn v => approx (1e~9, v, 0.6)) (#fillOpacity st) = SOME true
             andalso #fillRule st = SOME SvgStyle.EvenOdd);
      check ("strokeHex & stroke props",
             (case #stroke st of SOME (SvgStyle.PaintColor col) => Color.toHex col = "#ff0000" | _ => false)
             andalso #strokeLinecap st = SOME SvgStyle.RoundCap
             andalso #strokeLinejoin st = SOME SvgStyle.Bevel
             andalso Option.map List.length (#strokeDasharray st) = SOME 2
             andalso Option.isSome (#strokeDashoffset st));
      check ("opacity, paintOrder, nonScalingStroke",
             Option.map (fn v => approx (1e~9, v, 0.9)) (#opacity st) = SOME true
             andalso #paintOrder st = SOME [SvgStyle.StepStroke, SvgStyle.StepFill, SvgStyle.StepMarkers]
             andalso #vectorEffect st = SOME SvgStyle.NonScalingStroke);
      check ("typography modifiers",
             #fontFamily st = SOME "Inter, sans-serif"
             andalso #fontWeight st = SOME "600"
             andalso #textAnchor st = SOME SvgStyle.AnchorMiddle
             andalso #dominantBaseline st = SOME SvgStyle.BaselineCentral);
      check ("aria, role, data upsert, rawAttr",
             #ariaLabel c = SOME "Series A"
             andalso #role c = SOME "graphics-symbol"
             andalso #dataAttrs c = [("idx", "2")]
             andalso List.length (#extraAttrs c) = 1);
      check ("invalid fillHex raises SVG-INVALID-COLOR",
             raisesSvgCode "SVG-INVALID-COLOR" (fn () => SvgBuild.fillHex "not-a-color"));
      check ("invalid strokeHex raises SVG-INVALID-COLOR",
             raisesSvgCode "SVG-INVALID-COLOR" (fn () => SvgBuild.strokeHex "#zzzzzz"));
      check ("noFill, anchorStart/End, baselineMiddle/Hanging",
             let
               val c2 = SvgBuild.noFill (SvgBuild.anchorEnd (SvgBuild.baselineHanging Svg.emptyCommon))
               val c3 = SvgBuild.anchorStart (SvgBuild.baselineMiddle Svg.emptyCommon)
             in
               (case #fill (#style c2) of SOME SvgStyle.PaintNone => true | _ => false)
               andalso #textAnchor (#style c2) = SOME SvgStyle.AnchorEnd
               andalso #dominantBaseline (#style c2) = SOME SvgStyle.BaselineHanging
               andalso #textAnchor (#style c3) = SOME SvgStyle.AnchorStart
               andalso #dominantBaseline (#style c3) = SOME SvgStyle.BaselineMiddle
             end)
    end

  fun testTransformCompositionAndRefs () =
    let
      val c =
        List.foldl (fn (m, acc) => m acc) Svg.emptyCommon [
          SvgBuild.translate (10.0, 20.0),
          SvgBuild.scale (2.0, 3.0),
          SvgBuild.rotate 90.0,
          SvgBuild.rotateAround (45.0, 5.0, 6.0),
          SvgBuild.matrix Geom2d.identity,
          SvgBuild.transform [SvgTransform.SkewX 15.0],
          SvgBuild.fillRef "grad1",
          SvgBuild.clipPath "clip1",
          SvgBuild.mask "#mask1",
          SvgBuild.filter "url(#filt1)",
          SvgBuild.markerStart "arrow-s",
          SvgBuild.markerMid "url(#dot)",
          SvgBuild.markerEnd "arrow-e"
        ]
      val st = #style c
      (* Check transform composition order: translate(10, 20) then scale(2, 2) on (3, 4) -> (16, 28) *)
      val cOrd =
        SvgBuild.scale (2.0, 2.0) (SvgBuild.translate (10.0, 20.0) Svg.emptyCommon)
      val pt = Geom2d.applyPoint (SvgTransform.toMatrix (#transform cOrd), Geom2d.pt (3.0, 4.0))
    in
      check ("6 transforms appended in order", List.length (#transform c) = 6);
      check ("left-to-right transform composition",
             approx (1e~9, #x pt, 16.0) andalso approx (1e~9, #y pt, 28.0));
      check ("fillRef creates #grad1 PaintServer",
             case #fill st of
               SOME (SvgStyle.PaintServer {iri = "#grad1", fallback = NONE}) => true
             | _ => false);
      check ("clipPath/mask/filter normalize bare, #id, and url(#id)",
             #clipPath st = SOME "url(#clip1)"
             andalso #mask st = SOME "url(#mask1)"
             andalso #filter st = SOME "url(#filt1)");
      check ("markerStart/Mid/End normalize bare and url(#id)",
             #markerStart st = SOME "url(#arrow-s)"
             andalso #markerMid st = SOME "url(#dot)"
             andalso #markerEnd st = SOME "url(#arrow-e)")
    end

  fun testConstructorsAndRoundTrip () =
    let
      val nodes = [
        SvgBuild.title "Diagram",
        SvgBuild.desc "Test scene",
        SvgBuild.styleSheet ".box { stroke-width: 2; }",
        SvgBuild.defs [
          SvgBuild.symbol [SvgBuild.id "dot"] {minX = 0.0, minY = 0.0, width = 10.0, height = 10.0} [
            SvgBuild.circle [SvgBuild.fillColor Color.black] {cx = 5.0, cy = 5.0, r = 4.0}
          ],
          SvgBuild.linearGradient {
            id = "lg1", x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 0.0,
            stops = [(0.0, Color.black), (1.0, Color.white)]
          },
          SvgBuild.radialGradient {
            id = "rg1", cx = 0.5, cy = 0.5, r = 0.5,
            stops = [(0.0, Color.white), (1.0, Color.black)]
          },
          SvgBuild.arrowMarker {
            id = "arr-bi", size = 10.0, paint = SvgStyle.PaintColor Color.black, bidirectional = true
          },
          SvgBuild.arrowMarker {
            id = "arr-uni", size = 8.0, paint = SvgStyle.PaintCurrentColor, bidirectional = false
          },
          SvgBuild.clipRect {id = "cr1", x = 0.0, y = 0.0, width = 200.0, height = 100.0},
          SvgBuild.dropShadowFilter {id = "ds1", dx = 2.0, dy = 3.0, stdDeviation = 4.0, color = Color.black}
        ],
        SvgBuild.g [SvgBuild.id "scene", SvgBuild.clipPath "cr1"] [
          SvgBuild.rect [SvgBuild.cls "box", SvgBuild.fillRef "lg1"] {x = 10.0, y = 10.0, width = 40.0, height = 20.0},
          SvgBuild.roundedRect [SvgBuild.fillRef "rg1"] {x = 60.0, y = 10.0, width = 40.0, height = 20.0, rx = 4.0, ry = 4.0},
          SvgBuild.circle [SvgBuild.filter "ds1"] {cx = 130.0, cy = 20.0, r = 10.0},
          SvgBuild.ellipse [SvgBuild.noFill, SvgBuild.strokeColor Color.black] {cx = 160.0, cy = 20.0, rx = 12.0, ry = 6.0},
          SvgBuild.line [SvgBuild.strokeColor Color.black, SvgBuild.markerStart "arr-bi", SvgBuild.markerEnd "arr-uni"]
            {x1 = 10.0, y1 = 60.0, x2 = 100.0, y2 = 60.0},
          SvgBuild.polyline [SvgBuild.noFill, SvgBuild.strokeHex "#00aa00"]
            [Geom2d.pt (10.0, 80.0), Geom2d.pt (50.0, 70.0), Geom2d.pt (90.0, 85.0)],
          SvgBuild.polygon [SvgBuild.fillHex "#0000ff"]
            [Geom2d.pt (110.0, 85.0), Geom2d.pt (130.0, 65.0), Geom2d.pt (150.0, 85.0)],
          SvgBuild.path [SvgBuild.noFill, SvgBuild.strokeColor Color.black]
            (SvgPath.parse "M 160 65 Q 175 85 190 65"),
          SvgBuild.use [] {href = "#dot", x = 180.0, y = 15.0},
          SvgBuild.anchor [] "https://example.org" [
            SvgBuild.text [SvgBuild.anchorStart, SvgBuild.fontSize 12.0] {x = 10.0, y = 95.0} "Hello"
          ],
          SvgBuild.textSpans [SvgBuild.fontSize 12.0] {x = 80.0, y = 95.0} [
            SvgBuild.tspan [SvgBuild.fontWeight "bold"] "A",
            SvgBuild.tspan [] "B"
          ]
        ]
      ]
      val d = SvgBuild.doc {width = 200.0, height = 100.0} nodes
      val xml = Svg.toString d
      val rt = Svg.parse xml
    in
      check ("full scene serializes without error", String.isSubstring "<svg" xml);
      check ("round-trip preserves top-level children count", List.length (#children (#root rt)) = 5);
      check ("built scene validates cleanly in Svg2", SvgValidate.isValid Svg.Svg2 rt);
      check ("arrowMarker bidirectional uses OrientAutoStartReverse & centered refX/refY",
             case SvgEdit.findById (d, "arr-bi") of
               SOME (Svg.Marker {orient = SOME Svg.OrientAutoStartReverse,
                                 refX = SOME (Svg.RefLen (CssValue.DimLen (rx, CssValue.Px))),
                                 refY = SOME (Svg.RefLen (CssValue.DimLen (ry, CssValue.Px))), ...}) =>
                 approx (1e~9, rx, 5.0) andalso approx (1e~9, ry, 5.0)
             | _ => false);
      check ("arrowMarker unidirectional uses OrientAuto",
             case SvgEdit.findById (d, "arr-uni") of
               SOME (Svg.Marker {orient = SOME Svg.OrientAuto, ...}) => true
             | _ => false)
    end

  fun testDefsBuilder () =
    let
      val b0 = SvgBuild.emptyDefs
      val (c1, b1) = SvgBuild.addClipRect {x = 0.0, y = 0.0, width = 100.0, height = 80.0} b0
      val (c2, b2) = SvgBuild.addClipRect {x = 10.0, y = 10.0, width = 50.0, height = 50.0} b1
      val (p1, b3) = SvgBuild.addLinearGradient {
        x1 = 0.0, y1 = 0.0, x2 = 1.0, y2 = 1.0,
        stops = [(0.0, Color.black), (1.0, Color.white)]
      } b2
      val (a1, b4) = SvgBuild.addArrowMarker {size = 6.0, paint = p1, bidirectional = false} b3
      val (badPrefId, b5) = SvgBuild.addDef "123:bad prefix"
        (fn i => SvgBuild.clipRect {id = i, x = 0.0, y = 0.0, width = 1.0, height = 1.0}) b4

      val vb = {minX = 0.0, minY = 0.0, width = 100.0, height = 80.0}
      val dEmpty = SvgBuild.buildDoc {width = NONE, height = NONE, viewBox = vb} b0
        [SvgBuild.rect [] {x = 0.0, y = 0.0, width = 10.0, height = 10.0}]
      val dFull = SvgBuild.buildDoc {width = SOME 100.0, height = SOME 80.0, viewBox = vb} b5
        [SvgBuild.rect [SvgBuild.fill p1, SvgBuild.clipPath c1] {x = 0.0, y = 0.0, width = 50.0, height = 40.0},
         SvgBuild.line [SvgBuild.strokeColor Color.black, SvgBuild.markerEnd a1]
           {x1 = 0.0, y1 = 0.0, x2 = 50.0, y2 = 40.0}]
    in
      check ("deterministic clip IDs", c1 = "clip-1" andalso c2 = "clip-2");
      check ("linear gradient returns #grad-1 PaintServer",
             case p1 of SvgStyle.PaintServer {iri = "#grad-1", fallback = NONE} => true | _ => false);
      check ("arrow marker ID", a1 = "arrow-1");
      check ("sanitized prefix produces valid NCName", XmlName.isNCName badPrefId);
      check ("all 5 defs recorded in order", List.length (SvgBuild.defsNodes b5) = 5);
      check ("buildDoc omits <defs> when empty",
             List.length (#children (#root dEmpty)) = 1
             andalso (case hd (#children (#root dEmpty)) of Svg.Defs _ => false | _ => true));
      check ("buildDoc prepends <defs> when non-empty",
             List.length (#children (#root dFull)) = 3
             andalso (case hd (#children (#root dFull)) of Svg.Defs {children, ...} => List.length children = 5 | _ => false));
      check ("buildDoc output passes SvgValidate", SvgValidate.isValid Svg.Svg2 dFull)
    end

  val tests =
    Test.describe "svg/build"
      [Test.it "modifiers-and-order" testModifiersAndOrder,
       Test.it "transform-composition-and-refs" testTransformCompositionAndRefs,
       Test.it "constructors-and-roundtrip" testConstructorsAndRoundTrip,
       Test.it "defs-builder" testDefsBuilder]
end

structure SvgBuildTestsMain = Main (struct val name = "svg/build" val tests = SvgBuildTests.tests end)
val () = SvgBuildTestsMain.main ()
