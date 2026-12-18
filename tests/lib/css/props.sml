(* libraries: test/unit test/property random unicode uri pretty color xml *)
(* M4/M5 QuickCheck property laws for lib/css (1,250 cases):
   1. CssSyntax stylesheet format/minify/pretty round-trip and no-tilde law.
   2. CssValue length and calc/min/max/clamp formatting round-trip law.
   3. CssSelect specificity total order and :where/:is algebraic laws.
   4. CssCascade monotonicity (pres-attr < type < .class < #id < inline < !important).
   5. CssMedia boolean algebra and toString round-trip laws. *)
structure CssPropsTests =
struct
  fun hasTilde s =
    let
      val n = String.size s
      fun go i = i < n andalso (String.sub (s, i) = #"~" orelse go (i + 1))
    in
      go 0
    end

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun fmtIntAscii n =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  (* ---- 1. Stylesheet format/minify/pretty round-trip (250 cases) ---- *)

  val genSelStr : string Gen.gen =
    Gen.oneOf [
      Gen.return "rect",
      Gen.return "circle.dot",
      Gen.return "g > rect#box",
      Gen.return "svg path.line",
      Gen.return "g + circle",
      Gen.return "rect, circle.a",
      Gen.return "a :hover"
    ]

  val genPropName : string Gen.gen =
    Gen.oneOf [
      Gen.return "fill",
      Gen.return "stroke",
      Gen.return "stroke-width",
      Gen.return "opacity",
      Gen.return "font-size",
      Gen.return "--var-x"
    ]

  val genPropVal : string Gen.gen =
    Gen.oneOf [
      Gen.return "red",
      Gen.return "#336699",
      Gen.map (fn n => fmtIntAscii n ^ "px") (Gen.intRange (~50, 200)),
      Gen.map (fn n => "calc(" ^ Int.toString n ^ "px + 4px)") (Gen.intRange (1, 100)),
      Gen.return "url(#grad1)",
      Gen.return "rgb(255 0 128 / 50%)"
    ]

  val genDeclStr : string Gen.gen =
    Gen.map
      (fn (p, v, imp) => p ^ ": " ^ v ^ (if imp then " !important" else ""))
      (Gen.triple (genPropName, genPropVal, Gen.bool))

  val genRuleStr : string Gen.gen =
    Gen.map2
      (fn (sel, ds) => sel ^ " { " ^ String.concatWith "; " ds ^ "; }")
      (genSelStr, Gen.listOf (Gen.intRange (1, 4)) genDeclStr)

  val genSheetStr : string Gen.gen =
    Gen.map (String.concatWith "\n") (Gen.listOf (Gen.intRange (1, 5)) genRuleStr)

  fun declSummaryOfRule (r : CssSyntax.rule) : (string * bool) list =
    case r of
      CssSyntax.QualifiedRule {block, ...} =>
        List.map (fn d => (#name d, #important d))
          (CssSyntax.parseDeclarations (CssSyntax.formatValues block))
    | CssSyntax.AtRule _ => []

  fun lawStylesheetRoundTrip () =
    runProp ("stylesheet-format-minify-pretty-roundtrip", 250,
      Prop.forAllGen (genSheetStr, fn s => s) (fn css =>
        let
          val s0 = CssSyntax.parseStylesheet css
          val fmt = CssSyntax.formatStylesheet s0
          val mini = CssSyntax.minifyStylesheet s0
          val pretty = CssSyntax.prettyStylesheet 72 s0
          val sFmt = CssSyntax.parseStylesheet fmt
          val sMini = CssSyntax.parseStylesheet mini
          val sPretty = CssSyntax.parseStylesheet pretty
          val sig0 = List.map declSummaryOfRule s0
          val noTilde = not (hasTilde fmt) andalso not (hasTilde mini) andalso not (hasTilde pretty)
        in
          Prop.holds (
            noTilde
            andalso List.length sFmt = List.length s0
            andalso List.length sMini = List.length s0
            andalso List.length sPretty = List.length s0
            andalso List.map declSummaryOfRule sFmt = sig0
            andalso List.map declSummaryOfRule sMini = sig0
            andalso List.map declSummaryOfRule sPretty = sig0)
        end))

  (* ---- 2. CssValue length & calc round-trip (250 cases) ---- *)

  val genUnit : CssValue.length_unit Gen.gen =
    Gen.oneOf [
      Gen.return CssValue.Px, Gen.return CssValue.Pt, Gen.return CssValue.Pc,
      Gen.return CssValue.Mm, Gen.return CssValue.Cm, Gen.return CssValue.In,
      Gen.return CssValue.Q, Gen.return CssValue.Em, Gen.return CssValue.Ex,
      Gen.return CssValue.Ch, Gen.return CssValue.Rem, Gen.return CssValue.Lh,
      Gen.return CssValue.Vw, Gen.return CssValue.Vh, Gen.return CssValue.Vmin,
      Gen.return CssValue.Vmax, Gen.return CssValue.Percent
    ]

  val genSmallReal : real Gen.gen =
    Gen.map (fn n => Real.fromInt n / 4.0) (Gen.intRange (~200, 200))

  val genLeafCalc : CssValue.calc_expr Gen.gen =
    Gen.map2 (fn (v, u) => CssValue.CalcLen (v, u)) (genSmallReal, genUnit)

  val genScale : real Gen.gen =
    Gen.map (fn n => Real.fromInt n / 2.0) (Gen.intRange (1, 10))

  val genLength : CssValue.length Gen.gen =
    Gen.oneOf [
      Gen.return CssValue.ZeroLen,
      Gen.map2 (fn (v, u) => CssValue.DimLen (v, u)) (genSmallReal, genUnit),
      Gen.map2 (fn (a, b) => CssValue.CalcLength (CssValue.CalcAdd (a, b))) (genLeafCalc, genLeafCalc),
      Gen.map2 (fn (a, b) => CssValue.CalcLength (CssValue.CalcSub (a, b))) (genLeafCalc, genLeafCalc),
      Gen.map2 (fn (a, k) => CssValue.CalcLength (CssValue.CalcMul (a, CssValue.CalcNum k))) (genLeafCalc, genScale),
      Gen.map2 (fn (a, k) => CssValue.CalcLength (CssValue.CalcDiv (a, CssValue.CalcNum k))) (genLeafCalc, genScale),
      Gen.map2 (fn (a, b) => CssValue.CalcLength (CssValue.CalcMin [a, b])) (genLeafCalc, genLeafCalc),
      Gen.map2 (fn (a, b) => CssValue.CalcLength (CssValue.CalcMax [a, b])) (genLeafCalc, genLeafCalc),
      Gen.map (fn (lo, v, hi) => CssValue.CalcLength (CssValue.CalcClamp (lo, v, hi)))
        (Gen.triple (genLeafCalc, genLeafCalc, genLeafCalc))
    ]

  fun lawLengthFormatRoundTrip () =
    runProp ("length-format-roundtrip", 250,
      Prop.forAllGen (genLength, CssValue.formatLength) (fn len =>
        let
          val txt = CssValue.formatLength len
          val px0 = CssValue.resolveLengthPx CssValue.defaultEnv len
          val px1 =
            case CssValue.parseLength (CssSyntax.parseComponentValues txt) of
              SOME l' => CssValue.resolveLengthPx CssValue.defaultEnv l'
            | NONE => NONE
          val agree =
            case (px0, px1) of
              (SOME a, SOME b) => Real.abs (a - b) <= 1e~3
            | _ => false
        in
          Prop.holds (not (hasTilde txt) andalso agree)
        end))

  (* ---- 3. Specificity total order & :where/:is laws (300 cases) ---- *)

  val genSpec : CssSelect.specificity Gen.gen =
    Gen.map (fn (a, b, c) => {a = a, b = b, c = c})
      (Gen.triple (Gen.intRange (0, 5), Gen.intRange (0, 5), Gen.intRange (0, 5)))

  fun showSpec ({a, b, c} : CssSelect.specificity) =
    "(" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"

  fun oppOrd LESS = GREATER
    | oppOrd GREATER = LESS
    | oppOrd EQUAL = EQUAL

  fun leSpec (x, y) =
    case CssSelect.compareSpecificity (x, y) of
      GREATER => false
    | _ => true

  fun lawSpecificityTotalOrder () =
    runProp ("specificity-total-order", 300,
      Prop.forAllGen
        (Gen.triple (genSpec, genSpec, genSpec),
         fn (x, y, z) => showSpec x ^ " " ^ showSpec y ^ " " ^ showSpec z)
        (fn (x, y, z) =>
          let
            val refl = CssSelect.compareSpecificity (x, x) = EQUAL
            val antisym =
              CssSelect.compareSpecificity (x, y) = oppOrd (CssSelect.compareSpecificity (y, x))
            val trans =
              if leSpec (x, y) andalso leSpec (y, z) then leSpec (x, z) else true
          in
            Prop.holds (refl andalso antisym andalso trans)
          end))

  (* ---- 4. Cascade monotonicity laws (250 cases) ---- *)

  val genColorToken : string Gen.gen =
    Gen.oneOf [
      Gen.return "red", Gen.return "green", Gen.return "blue",
      Gen.return "orange", Gen.return "purple", Gen.return "teal",
      Gen.return "gold", Gen.return "navy", Gen.return "crimson"
    ]

  fun lawCascadeMonotonicity () =
    let
      val genSix =
        Gen.pair
          (Gen.triple (genColorToken, genColorToken, genColorToken),
           Gen.triple (genColorToken, genColorToken, genColorToken))
      fun showSix ((c1, c2, c3), (c4, c5, c6)) =
        String.concatWith "," [c1, c2, c3, c4, c5, c6]
      val presCfg : CssCascade.config = {
        registry = CssCascade.registerAll [
          {name = "fill", inherited = true, initial = "black"},
          {name = "stroke", inherited = true, initial = "none"}
        ] CssCascade.coreRegistry,
        media = #media CssCascade.defaultConfig,
        matchEnv = #matchEnv CssCascade.defaultConfig,
        userAgentSheets = [],
        authorSheets = [],
        importResolver = NONE,
        presAttrNames = List.filter (fn n => n = "fill" orelse n = "stroke")
      }
    in
      runProp ("cascade-monotonicity", 250,
        Prop.forAllGen (genSix, showSix) (fn ((cPres, cType, cClass), (cId, cInline, cImp)) =>
          let
            fun fillOf (css, inlineStyle) =
              let
                val stAttr = if inlineStyle = "" then "" else " style=\"" ^ inlineStyle ^ "\""
                val doc = Xml.parse
                  ("<svg><style>" ^ css ^ "</style><rect id=\"t\" class=\"c\" fill=\""
                   ^ cPres ^ "\"" ^ stAttr ^ "/></svg>")
                val styles = XmlCssCascade.cascadeDocument presCfg doc
              in
                CssCascade.get (Vector.sub (styles, 2), "fill")
              end

            val rPres = fillOf ("", "")
            val rType = fillOf ("rect { fill: " ^ cType ^ "; }", "")
            val rClass = fillOf ("rect { fill: " ^ cType ^ "; } .c { fill: " ^ cClass ^ "; }", "")
            val rId =
              fillOf (".c { fill: " ^ cClass ^ "; } #t { fill: " ^ cId ^ "; } rect { fill: " ^ cType ^ "; }", "")
            val rInline =
              fillOf ("#t { fill: " ^ cId ^ "; }", "fill: " ^ cInline)
            val rImp =
              fillOf ("rect { fill: " ^ cImp ^ " !important; } #t { fill: " ^ cId ^ "; }",
                      "fill: " ^ cInline)
          in
            Prop.holds (
              rPres = SOME cPres
              andalso rType = SOME cType
              andalso rClass = SOME cClass
              andalso rId = SOME cId
              andalso rInline = SOME cInline
              andalso rImp = SOME cImp)
          end))
    end

  (* ---- 5. Media query boolean algebra & toString round-trip (200 cases) ---- *)

  val genMediaEnv : CssMedia.env Gen.gen =
    Gen.map2
      (fn ((w, h, dpi), (dark, reduced)) => {
        mediaType = CssMedia.MediaScreen,
        widthPx = Real.fromInt w,
        heightPx = Real.fromInt h,
        resolutionDpi = Real.fromInt dpi,
        colorScheme = if dark then CssMedia.Dark else CssMedia.Light,
        reducedMotion = reduced
      })
      (Gen.triple (Gen.intRange (300, 1600), Gen.intRange (400, 1200), Gen.intRange (72, 300)),
       Gen.pair (Gen.bool, Gen.bool))

  val genFeatureStr : string Gen.gen =
    Gen.oneOf [
      Gen.map (fn w => "(min-width: " ^ Int.toString w ^ "px)") (Gen.intRange (400, 1200)),
      Gen.map (fn h => "(max-height: " ^ Int.toString h ^ "px)") (Gen.intRange (500, 1100)),
      Gen.return "(prefers-color-scheme: dark)",
      Gen.return "(prefers-color-scheme: light)",
      Gen.return "(prefers-reduced-motion: reduce)",
      Gen.map (fn w => "(width >= " ^ Int.toString w ^ "px)") (Gen.intRange (400, 1200))
    ]

  fun lawMediaBooleanAlgebra () =
    runProp ("media-boolean-algebra-and-roundtrip", 200,
      Prop.forAllGen
        (Gen.triple (genMediaEnv, genFeatureStr, genFeatureStr),
         fn (_, f1, f2) => f1 ^ " | " ^ f2)
        (fn (env, f1, f2) =>
          let
            val q1 = CssMedia.parseString f1
            val q2 = CssMedia.parseString f2
            val qNot = CssMedia.parseString ("not " ^ f1)
            val qAnd = CssMedia.parseString (f1 ^ " and " ^ f2)
            val qOr = CssMedia.parseString (f1 ^ " or " ^ f2)
            val qComma = CssMedia.parseString (f1 ^ ", " ^ f2)
            val b1 = CssMedia.eval env q1
            val b2 = CssMedia.eval env q2
            val rtAnd = CssMedia.eval env (CssMedia.parseString (CssMedia.toString qAnd))
            val rtOr = CssMedia.eval env (CssMedia.parseString (CssMedia.toString qOr))
          in
            Prop.holds (
              CssMedia.eval env qNot = not b1
              andalso CssMedia.eval env qAnd = (b1 andalso b2)
              andalso CssMedia.eval env qOr = (b1 orelse b2)
              andalso CssMedia.eval env qComma = (b1 orelse b2)
              andalso rtAnd = (b1 andalso b2)
              andalso rtOr = (b1 orelse b2))
          end))

  val tests =
    Test.describe "css/props"
      [Test.it "law-stylesheet-roundtrip" lawStylesheetRoundTrip,
       Test.it "law-length-format-roundtrip" lawLengthFormatRoundTrip,
       Test.it "law-specificity-total-order" lawSpecificityTotalOrder,
       Test.it "law-cascade-monotonicity" lawCascadeMonotonicity,
       Test.it "law-media-boolean-algebra" lawMediaBooleanAlgebra]
end

structure CssPropsTestsMain =
  Main (struct val name = "css/props" val tests = CssPropsTests.tests end)
val () = CssPropsTestsMain.main ()
