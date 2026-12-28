(* libraries: test/unit unicode encoding uri pretty compress xml xlink color geom2d css *)
(* SvgStyle: paint parsing & formatting, SVG 1.1 color/opacity multiplicative
   downgrade, all 37 typed presentation properties, marker shorthand expansion,
   custom/var() CSS preservation, and merging. *)
structure SvgStyleTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun optRealApprox (eps, SOME a, SOME b) = approx (eps, a, b)
    | optRealApprox (_, NONE, NONE) = true
    | optRealApprox _ = false

  fun paintParsingBasics () =
    let
      val pNone = SvgStyle.parsePaint "  NONE  "
      val pCur = SvgStyle.parsePaint "currentColor"
      val pCurUpper = SvgStyle.parsePaint "CURRENTCOLOR"
      val pCtxFill = SvgStyle.parsePaint "context-fill"
      val pCtxStroke = SvgStyle.parsePaint "context-stroke"
      val pNamed = SvgStyle.parsePaint "RebeccaPurple"
      val pTrans = SvgStyle.parsePaint "transparent"
      val pHex = SvgStyle.parsePaint "#ff008880"
      val pRgba = SvgStyle.parsePaint "rgba(255, 0, 128, 0.5)"
      val pOklch = SvgStyle.parsePaint "oklch(0.65 0.2 30 / 0.5)"
      val pUrlOnly = SvgStyle.parsePaint "url(#grad-1)"
      val pUrlQuoted = SvgStyle.parsePaint "url(\"my file.svg#g1\")"
      val pUrlNone = SvgStyle.parsePaint "url(#g) none"
      val pUrlCur = SvgStyle.parsePaint "url('#g') currentColor"
      val pUrlColor = SvgStyle.parsePaint "url(#g) #ff0000"
      val pUrlRgba = SvgStyle.parsePaint "url(#g) rgb(0 128 255 / 50%)"
    in
      check ("none", case pNone of SOME SvgStyle.PaintNone => true | _ => false);
      check ("currentColor", case pCur of SOME SvgStyle.PaintCurrentColor => true | _ => false);
      check ("CURRENTCOLOR", case pCurUpper of SOME SvgStyle.PaintCurrentColor => true | _ => false);
      check ("context-fill", case pCtxFill of SOME SvgStyle.ContextFill => true | _ => false);
      check ("context-stroke", case pCtxStroke of SOME SvgStyle.ContextStroke => true | _ => false);
      check ("RebeccaPurple",
             case pNamed of SOME (SvgStyle.PaintColor c) => Color.toHex c = "#663399" | _ => false);
      check ("transparent",
             case pTrans of SOME (SvgStyle.PaintColor c) => Real.== (Color.alpha c, 0.0) | _ => false);
      check ("hex8",
             case pHex of SOME (SvgStyle.PaintColor c) => Color.toHex c = "#ff008880" | _ => false);
      check ("rgba",
             case pRgba of SOME (SvgStyle.PaintColor c) => approx (1e~6, Color.alpha c, 0.5) | _ => false);
      check ("oklch",
             case pOklch of SOME (SvgStyle.PaintColor c) => approx (1e~6, Color.alpha c, 0.5) | _ => false);
      check ("url(#grad-1)",
             case pUrlOnly of
               SOME (SvgStyle.PaintServer {iri = "#grad-1", fallback = NONE}) => true
             | _ => false);
      check ("url quoted with space",
             case pUrlQuoted of
               SOME (SvgStyle.PaintServer {iri = "my file.svg#g1", fallback = NONE}) => true
             | _ => false);
      check ("url + none fallback",
             case pUrlNone of
               SOME (SvgStyle.PaintServer {iri = "#g", fallback = SOME SvgStyle.PaintNone}) => true
             | _ => false);
      check ("url + currentColor fallback",
             case pUrlCur of
               SOME (SvgStyle.PaintServer {iri = "#g", fallback = SOME SvgStyle.PaintCurrentColor}) => true
             | _ => false);
      check ("url + hex fallback",
             case pUrlColor of
               SOME (SvgStyle.PaintServer {iri = "#g", fallback = SOME (SvgStyle.PaintColor c)}) =>
                 Color.toHex c = "#ff0000"
             | _ => false);
      check ("url + CSS4 rgba fallback",
             case pUrlRgba of
               SOME (SvgStyle.PaintServer {iri = "#g", fallback = SOME (SvgStyle.PaintColor c)}) =>
                 approx (1e~6, Color.alpha c, 0.5)
             | _ => false);
      check ("reject empty", not (isSome (SvgStyle.parsePaint "")));
      check ("reject whitespace", not (isSome (SvgStyle.parsePaint "   ")));
      check ("reject invalid color", not (isSome (SvgStyle.parsePaint "not-a-color")));
      check ("reject invalid fallback", not (isSome (SvgStyle.parsePaint "url(#g) bogus")));
      check ("reject nested url fallback", not (isSome (SvgStyle.parsePaint "url(#g) url(#h)")))
    end

  fun paintFormattingAndSvg11Downgrade () =
    let
      val redHalf = Color.fromRgba8 (255, 0, 0, 0.5)
      val blueOpaque = Color.fromRgb8 (0, 0, 255)
      val rMod = SvgStyle.formatPaint {svg1_1 = false} (SvgStyle.PaintColor redHalf)
      val r11 = SvgStyle.formatPaint {svg1_1 = true} (SvgStyle.PaintColor redHalf)
      val r11Opaque = SvgStyle.formatPaint {svg1_1 = true} (SvgStyle.PaintColor blueOpaque)
      val rSrv =
        SvgStyle.formatPaint {svg1_1 = true}
          (SvgStyle.PaintServer {iri = "#g1", fallback = SOME (SvgStyle.PaintColor redHalf)})
      val rSpaceUrl =
        SvgStyle.formatPaint {svg1_1 = false}
          (SvgStyle.PaintServer {iri = "a b.svg#g", fallback = NONE})
    in
      check ("modern translucent keeps extraOpacity NONE",
             not (isSome (#extraOpacity rMod))
             andalso (case SvgStyle.parsePaint (#value rMod) of
                        SOME (SvgStyle.PaintColor c) => Color.approxEqual 1e~2 (c, redHalf)
                      | _ => false));
      check ("svg1_1 splits alpha from color",
             #value r11 = "#ff0000" andalso optRealApprox (1e~6, #extraOpacity r11, SOME 0.5));
      check ("svg1_1 opaque color has no extraOpacity",
             #value r11Opaque = "#0000ff" andalso not (isSome (#extraOpacity r11Opaque)));
      check ("svg1_1 downgrades PaintServer fallback color",
             #value rSrv = "url(#g1) #ff0000"
             andalso optRealApprox (1e~6, #extraOpacity rSrv, SOME 0.5));
      check ("url with space is quoted and round-trips",
             #value rSpaceUrl = "url(\"a b.svg#g\")"
             andalso (case SvgStyle.parsePaint (#value rSpaceUrl) of
                        SOME (SvgStyle.PaintServer {iri = "a b.svg#g", fallback = NONE}) => true
                      | _ => false));
      check ("keywords format cleanly",
             #value (SvgStyle.formatPaint {svg1_1 = false} SvgStyle.PaintNone) = "none"
             andalso #value (SvgStyle.formatPaint {svg1_1 = false} SvgStyle.PaintCurrentColor) = "currentColor"
             andalso #value (SvgStyle.formatPaint {svg1_1 = false} SvgStyle.ContextFill) = "context-fill"
             andalso #value (SvgStyle.formatPaint {svg1_1 = false} SvgStyle.ContextStroke) = "context-stroke")
    end

  fun all37PropsRoundTrip () =
    let
      val css = String.concat [
        "fill: #112233; ",
        "fill-rule: evenodd; ",
        "fill-opacity: 0.75; ",
        "stroke: context-stroke; ",
        "stroke-width: 2.5px; ",
        "stroke-opacity: 80%; ",
        "stroke-linecap: round; ",
        "stroke-linejoin: miter-clip; ",
        "stroke-miterlimit: 8; ",
        "stroke-dasharray: 4px, 2px 1em; ",
        "stroke-dashoffset: 1.5px; ",
        "opacity: 0.9; ",
        "paint-order: stroke fill markers; ",
        "vector-effect: non-scaling-stroke; ",
        "marker-start: url(#m1); ",
        "marker-mid: url(#m2); ",
        "marker-end: url(#m3); ",
        "clip-path: url(#clip1); ",
        "clip-rule: evenodd; ",
        "mask: url(#mask1); ",
        "filter: url(#filt1); ",
        "color: rebeccapurple; ",
        "color-interpolation: linearRGB; ",
        "color-interpolation-filters: sRGB; ",
        "display: inline; ",
        "visibility: hidden; ",
        "overflow: visible; ",
        "mix-blend-mode: multiply; ",
        "isolation: isolate; ",
        "font-family: \"Inter\", sans-serif; ",
        "font-size: 14px; ",
        "font-weight: 700; ",
        "font-style: italic; ",
        "text-anchor: middle; ",
        "dominant-baseline: central; ",
        "letter-spacing: 0.5px; ",
        "white-space: pre"
      ]
      val p1 = SvgStyle.fromDeclarations (CssSyntax.parseDeclarations css)
      val declsOut = SvgStyle.toDeclarations {svg1_1 = false, precision = 4} p1
      val p2 = SvgStyle.fromDeclarations declsOut
    in
      check ("no customDecls for all 37 typed props",
             List.null (#customDecls p1) andalso List.null (#customDecls p2));
      check ("37 declarations emitted", List.length declsOut = 37);
      check ("fillRule evenodd", #fillRule p2 = SOME SvgStyle.EvenOdd);
      check ("fillOpacity 0.75", optRealApprox (1e~6, #fillOpacity p2, SOME 0.75));
      check ("stroke context-stroke",
             case #stroke p2 of SOME SvgStyle.ContextStroke => true | _ => false);
      check ("strokeOpacity 0.8 from 80%", optRealApprox (1e~6, #strokeOpacity p2, SOME 0.8));
      check ("strokeLinecap round", #strokeLinecap p2 = SOME SvgStyle.RoundCap);
      check ("strokeLinejoin miter-clip", #strokeLinejoin p2 = SOME SvgStyle.MiterClip);
      check ("strokeMiterlimit 8", optRealApprox (1e~6, #strokeMiterlimit p2, SOME 8.0));
      check ("strokeDasharray len 3",
             case #strokeDasharray p2 of SOME [_, _, _] => true | _ => false);
      check ("opacity 0.9", optRealApprox (1e~6, #opacity p2, SOME 0.9));
      check ("paintOrder stroke fill markers",
             #paintOrder p2 = SOME [SvgStyle.StepStroke, SvgStyle.StepFill, SvgStyle.StepMarkers]);
      check ("vectorEffect non-scaling-stroke",
             #vectorEffect p2 = SOME SvgStyle.NonScalingStroke);
      check ("markers preserved",
             #markerStart p2 = SOME "url(#m1)"
             andalso #markerMid p2 = SOME "url(#m2)"
             andalso #markerEnd p2 = SOME "url(#m3)");
      check ("clip/mask/filter preserved",
             #clipPath p2 = SOME "url(#clip1)"
             andalso #clipRule p2 = SOME SvgStyle.EvenOdd
             andalso #mask p2 = SOME "url(#mask1)"
             andalso #filter p2 = SOME "url(#filt1)");
      check ("colorInterpolation & filters",
             #colorInterpolation p2 = SOME SvgStyle.InterpLinearRgb
             andalso #colorInterpolationFilters p2 = SOME SvgStyle.InterpSRgb);
      check ("display/visibility/overflow/blend/isolation",
             #display p2 = SOME "inline"
             andalso #visibility p2 = SOME SvgStyle.Hidden
             andalso #overflow p2 = SOME "visible"
             andalso #mixBlendMode p2 = SOME "multiply"
             andalso #isolation p2 = SOME "isolate");
      check ("typography fields",
             #fontWeight p2 = SOME "700"
             andalso #fontStyle p2 = SOME "italic"
             andalso #textAnchor p2 = SOME SvgStyle.AnchorMiddle
             andalso #dominantBaseline p2 = SOME SvgStyle.BaselineCentral
             andalso #whiteSpace p2 = SOME "pre");
      (* Verify stroke-dasharray: none and paint-order: normal *)
      let
        val pSpecial =
          SvgStyle.fromDeclarations
            (CssSyntax.parseDeclarations "stroke-dasharray: none; paint-order: normal; stroke-linejoin: arcs")
        val sOut =
          CssSyntax.formatDeclarations (SvgStyle.toDeclarations {svg1_1 = false, precision = 4} pSpecial)
      in
        check ("dasharray none -> SOME []",
               case #strokeDasharray pSpecial of SOME [] => true | _ => false);
        check ("paint-order normal -> [Fill, Stroke, Markers]",
               #paintOrder pSpecial = SOME [SvgStyle.StepFill, SvgStyle.StepStroke, SvgStyle.StepMarkers]);
        check ("stroke-linejoin arcs", #strokeLinejoin pSpecial = SOME SvgStyle.ArcsJoin);
        check ("dasharray none emits none",
               String.isSubstring "stroke-dasharray: none" sOut)
      end
    end

  fun shorthandMultiplicativeOpacityAndCustomDecls () =
    let
      val pMarker =
        SvgStyle.fromDeclarations
          (CssSyntax.parseDeclarations "marker: url(#dot); marker-end: url(#arrow)")
      val pAlpha =
        SvgStyle.fromDeclarations
          (CssSyntax.parseDeclarations
             "fill: rgba(255, 0, 0, 0.5); fill-opacity: 0.5; stroke: oklch(0.6 0.15 240 / 0.5); stroke-opacity: 0.4")
      val decls11 = SvgStyle.toDeclarations {svg1_1 = true, precision = 4} pAlpha
      val p11 = SvgStyle.fromDeclarations decls11
      val pCust =
        SvgStyle.fromDeclarations
          (CssSyntax.parseDeclarations
             "--series-1: #0072b2; --Series-1: #d55e00; fill: var(--series-1); font-size: large; cursor: pointer")
      val declsCust = SvgStyle.toDeclarations {svg1_1 = false, precision = 4} pCust
      val pCustRt = SvgStyle.fromDeclarations declsCust
      val merged =
        SvgStyle.merge
          (SvgStyle.fromDeclarations (CssSyntax.parseDeclarations "fill: red; stroke: blue; --a: 1; --b: 2"),
           SvgStyle.fromDeclarations (CssSyntax.parseDeclarations "fill: green; --a: 9"))
      val nanRaises =
        (ignore (SvgStyle.toDeclarations {svg1_1 = false, precision = 4}
                   {
                     fill = NONE, fillRule = NONE, fillOpacity = NONE,
                     stroke = NONE, strokeWidth = NONE, strokeOpacity = NONE,
                     strokeLinecap = NONE, strokeLinejoin = NONE, strokeMiterlimit = NONE,
                     strokeDasharray = NONE, strokeDashoffset = NONE,
                     opacity = SOME (0.0 / 0.0),
                     paintOrder = NONE, vectorEffect = NONE,
                     markerStart = NONE, markerMid = NONE, markerEnd = NONE,
                     clipPath = NONE, clipRule = NONE, mask = NONE, filter = NONE,
                     color = NONE, colorInterpolation = NONE, colorInterpolationFilters = NONE,
                     display = NONE, visibility = NONE, overflow = NONE,
                     mixBlendMode = NONE, isolation = NONE,
                     fontFamily = NONE, fontSize = NONE, fontWeight = NONE, fontStyle = NONE,
                     textAnchor = NONE, dominantBaseline = NONE, letterSpacing = NONE,
                     whiteSpace = NONE, customDecls = []
                   });
         false)
        handle SvgNum.SvgNumberError _ => true
    in
      check ("marker shorthand expands and marker-end overrides",
             #markerStart pMarker = SOME "url(#dot)"
             andalso #markerMid pMarker = SOME "url(#dot)"
             andalso #markerEnd pMarker = SOME "url(#arrow)");
      check ("svg1_1 fill-opacity combines multiplicatively (0.5 * 0.5 = 0.25)",
             optRealApprox (1e~6, #fillOpacity p11, SOME 0.25)
             andalso (case #fill p11 of
                        SOME (SvgStyle.PaintColor c) => Color.toHex c = "#ff0000"
                      | _ => false));
      check ("svg1_1 stroke-opacity combines multiplicatively (0.5 * 0.4 = 0.2)",
             optRealApprox (1e~6, #strokeOpacity p11, SOME 0.2));
      check ("custom properties, var(), untyped keywords, unknown props preserved",
             not (isSome (#fill pCust))
             andalso not (isSome (#fontSize pCust))
             andalso List.length (#customDecls pCust) = 5
             andalso List.length (#customDecls pCustRt) = 5
             andalso List.exists (fn d => #name d = "--series-1") (#customDecls pCustRt)
             andalso List.exists (fn d => #name d = "--Series-1") (#customDecls pCustRt)
             andalso List.exists (fn d => #name d = "cursor") (#customDecls pCustRt));
      check ("merge overrides typed fields and customDecls cleanly",
             (case (#fill merged, #stroke merged) of
                (SOME (SvgStyle.PaintColor f), SOME (SvgStyle.PaintColor s)) =>
                  Color.toHex f = "#008000" andalso Color.toHex s = "#0000ff"
              | _ => false)
             andalso List.length (#customDecls merged) = 2
             andalso String.isSubstring "--a: 9" (CssSyntax.formatDeclarations (#customDecls merged)));
      check ("non-finite opacity raises SvgNumberError", nanRaises)
    end

  fun auditRegressions () =
    let
      val typedRed = SvgStyle.fromDeclarations (CssSyntax.parseDeclarations "fill: #ff0000")
      val varFill = SvgStyle.fromDeclarations (CssSyntax.parseDeclarations "fill: var(--brand)")
      val mTypedToVar = SvgStyle.merge (typedRed, varFill)
      val mVarToTyped = SvgStyle.merge (varFill, typedRed)
      val declsTypedToVar = SvgStyle.toDeclarations {svg1_1 = false, precision = 4} mTypedToVar
      val declsVarToTyped = SvgStyle.toDeclarations {svg1_1 = false, precision = 4} mVarToTyped
      val ctrlIri = "a\nb\rc.svg#g"
      val fmtCtrl =
        SvgStyle.formatPaint {svg1_1 = false}
          (SvgStyle.PaintServer {iri = ctrlIri, fallback = NONE})
      val reparsedCtrl = SvgStyle.parsePaint (#value fmtCtrl)
    in
      check ("merge(typed fill, var() fill) clears typed fill and keeps customDecl",
             not (isSome (#fill mTypedToVar))
             andalso List.length declsTypedToVar = 1
             andalso String.isSubstring "var(--brand)" (CssSyntax.formatDeclarations declsTypedToVar));
      check ("merge(var() fill, typed fill) drops stale customDecl and keeps typed fill",
             (case #fill mVarToTyped of
                SOME (SvgStyle.PaintColor c) => Color.toHex c = "#ff0000"
              | _ => false)
             andalso List.null (#customDecls mVarToTyped)
             andalso List.length declsVarToTyped = 1);
      check ("formatPaint escapes newline/CR in url() without emitting raw control chars",
             not (String.isSubstring "\n" (#value fmtCtrl))
             andalso not (String.isSubstring "\r" (#value fmtCtrl))
             andalso (case reparsedCtrl of
                        SOME (SvgStyle.PaintServer {iri, fallback = NONE}) => iri = ctrlIri
                      | _ => false))
    end

  val tests =
    Test.describe "svg/style"
      [Test.it "paint-parsing-basics" paintParsingBasics,
       Test.it "paint-formatting-and-svg11-downgrade" paintFormattingAndSvg11Downgrade,
       Test.it "all-37-props-round-trip" all37PropsRoundTrip,
       Test.it "shorthand-opacity-and-custom-decls" shorthandMultiplicativeOpacityAndCustomDecls,
       Test.it "audit-regressions" auditRegressions]
end

structure SvgStyleTestsMain = Main (struct val name = "svg/style" val tests = SvgStyleTests.tests end)
val () = SvgStyleTestsMain.main ()
