(* libraries: test/unit unicode uri pretty color xml *)
(* M5 tests for CssMedia (Media Queries Level 4) and CssSheet (structured
   stylesheets, @media, @supports, @namespace, @import, @font-face,
   @keyframes, and serialization). *)
structure CssMediaAndSheetTests =
struct
  val check = Expect.that

  val lightScreen : CssMedia.env = CssMedia.defaultEnv

  val darkMobile : CssMedia.env = {
    mediaType = CssMedia.MediaScreen,
    widthPx = 375.0,
    heightPx = 812.0,
    resolutionDpi = 192.0,
    colorScheme = CssMedia.Dark,
    reducedMotion = true
  }

  val printEnv : CssMedia.env = {
    mediaType = CssMedia.MediaPrint,
    widthPx = 816.0,
    heightPx = 1056.0,
    resolutionDpi = 300.0,
    colorScheme = CssMedia.Light,
    reducedMotion = false
  }

  fun testMediaTypesAndBooleanAlgebra () =
    let
      fun evalS env s = CssMedia.eval env (CssMedia.parseString s)
    in
      check ("empty query list is true", evalS lightScreen "");
      check ("all matches screen and print",
             evalS lightScreen "all" andalso evalS printEnv "all");
      check ("screen vs print",
             evalS lightScreen "screen"
             andalso not (evalS lightScreen "print")
             andalso evalS printEnv "print"
             andalso not (evalS printEnv "screen"));
      check ("only screen", evalS lightScreen "only screen");
      check ("not negates entire typed query",
             not (evalS printEnv "not print and (min-width: 500px)")
             andalso evalS printEnv "not print and (min-width: 2000px)"
             andalso evalS lightScreen "not print and (min-width: 500px)");
      check ("comma list is logical OR",
             evalS lightScreen "print, (min-width: 700px)"
             andalso evalS printEnv "print, (min-width: 2000px)");
      check ("malformed query becomes not all without breaking comma siblings",
             not (evalS lightScreen "screen and or (width: 800px)")
             andalso evalS lightScreen "screen and or (width: 800px), screen");
      check ("and / or / not nested conditions",
             evalS lightScreen "((min-width: 600px) and (max-width: 1000px))"
             andalso evalS darkMobile "(prefers-color-scheme: dark) and (prefers-reduced-motion: reduce)"
             andalso evalS lightScreen "(not (prefers-color-scheme: dark)) and ((width: 800px) or (width: 1024px))");
      check ("three-valued Kleene unknown feature logic",
             not (evalS lightScreen "(nonexistent-feature: 1)")
             andalso not (evalS lightScreen "not (nonexistent-feature: 1)")
             andalso evalS lightScreen "(nonexistent-feature: 1) or (min-width: 600px)");
      check ("invalid/unrecognized feature values evaluate to unknown under not()",
             not (evalS lightScreen "not (prefers-color-scheme: neon)")
             andalso not (evalS lightScreen "not (prefers-reduced-motion: maybe)")
             andalso not (evalS lightScreen "not (orientation: diagonal)")
             andalso not (evalS lightScreen "not (width: bogus)")
             andalso not (evalS lightScreen "not (400px <= width <= bogus)"));
      check ("percentage lengths rejected as unknown in width/height media features",
             not (evalS lightScreen "(min-width: 50%)")
             andalso not (evalS lightScreen "not (min-width: 50%)")
             andalso not (evalS lightScreen "(width >= calc(50% + 10px))"));
      check ("deeply nested media parens handled safely without stack overflow",
             let
               val opens = String.concat (List.tabulate (160, fn _ => "("))
               val closes = String.concat (List.tabulate (160, fn _ => ")"))
             in
               not (evalS lightScreen (opens ^ "min-width: 600px" ^ closes))
             end)
    end

  fun testMediaFeaturesAndRanges () =
    let
      fun evalS env s = CssMedia.eval env (CssMedia.parseString s)
      val qRoundTrip = CssMedia.parseString "screen and (min-width: 600px), (prefers-color-scheme: dark)"
      val qStr = CssMedia.toString qRoundTrip
    in
      check ("width / min-width / max-width",
             evalS lightScreen "(width: 800px)"
             andalso evalS lightScreen "(min-width: 800px)"
             andalso not (evalS lightScreen "(min-width: 801px)")
             andalso evalS darkMobile "(max-width: 400px)");
      check ("height / min-height / max-height",
             evalS lightScreen "(height: 600px)"
             andalso evalS darkMobile "(min-height: 800px)");
      check ("aspect-ratio and range syntax",
             evalS lightScreen "(aspect-ratio: 4 / 3)"
             andalso evalS lightScreen "(min-aspect-ratio: 1 / 1)"
             andalso evalS darkMobile "(max-aspect-ratio: 1 / 2)");
      check ("resolution dpi/dpcm/dppx",
             evalS darkMobile "(resolution: 2dppx)"
             andalso evalS darkMobile "(min-resolution: 192dpi)"
             andalso evalS printEnv "(min-resolution: 200dpi)"
             andalso not (evalS lightScreen "(min-resolution: 2dppx)"));
      check ("prefers-color-scheme light vs dark",
             evalS lightScreen "(prefers-color-scheme: light)"
             andalso not (evalS lightScreen "(prefers-color-scheme: dark)")
             andalso evalS darkMobile "(prefers-color-scheme: dark)"
             andalso not (evalS darkMobile "(prefers-color-scheme: light)"));
      check ("prefers-reduced-motion discrete and boolean",
             evalS darkMobile "(prefers-reduced-motion: reduce)"
             andalso evalS darkMobile "(prefers-reduced-motion)"
             andalso evalS lightScreen "(prefers-reduced-motion: no-preference)"
             andalso not (evalS lightScreen "(prefers-reduced-motion)"));
      check ("Level 4 range syntax single and double bounds",
             evalS lightScreen "(width >= 800px)"
             andalso evalS lightScreen "(400px <= width <= 900px)"
             andalso not (evalS darkMobile "(400px <= width <= 900px)")
             andalso evalS lightScreen "(900px > width > 700px)"
             andalso evalS lightScreen "(height < 700px)");
      check ("toString round-trip preserves evaluation",
             evalS lightScreen qStr = CssMedia.eval lightScreen qRoundTrip
             andalso evalS darkMobile qStr = CssMedia.eval darkMobile qRoundTrip
             andalso evalS printEnv qStr = CssMedia.eval printEnv qRoundTrip)
    end

  fun testStructuredSheet () =
    let
      val css =
        "@charset \"utf-8\";\n"
        ^ "@import \"theme.css\" screen and (min-width: 600px);\n"
        ^ "@namespace svg \"http://www.w3.org/2000/svg\";\n"
        ^ "@font-face { font-family: \"Inter\"; src: url(\"inter.woff2\") format(\"woff2\"), url(\"inter.ttf\"); font-weight: 400; font-style: normal; unicode-range: U+0000-00FF; }\n"
        ^ "@keyframes pulse { from { opacity: 0; } 50%, 100% { opacity: 1; } }\n"
        ^ "@supports (fill: red) { svg|rect { fill: red; } }\n"
        ^ "@media (prefers-color-scheme: dark) { rect { fill: white; } }\n"
        ^ "bad###selector { fill: pink; }\n"
        ^ "circle.dot { fill: green !important; }\n"
      val items = CssSheet.parse css
      val rt1 = CssSheet.parse (CssSheet.toString items)
      val rt2 = CssSheet.parse (CssSheet.pretty 72 items)
    in
      (* bad###selector dropped -> 8 valid items *)
      check ("CssSheet.parse drops bad selector rule and keeps 8 structured items",
             List.length items = 8);
      check ("OtherAtRule for @charset",
             case List.nth (items, 0) of
               CssSheet.OtherAtRule {name = "charset", block = NONE, ...} => true
             | _ => false);
      check ("ImportRule with media query",
             case List.nth (items, 1) of
               CssSheet.ImportRule {uri = "theme.css", query = SOME q} =>
                 CssMedia.eval lightScreen q andalso not (CssMedia.eval darkMobile q)
             | _ => false);
      check ("NamespaceRule with prefix svg",
             case List.nth (items, 2) of
               CssSheet.NamespaceRule {prefix = SOME "svg", uri = "http://www.w3.org/2000/svg"} => true
             | _ => false);
      check ("FontFaceRule extracts descriptors",
             case List.nth (items, 3) of
               CssSheet.FontFaceRule ff =>
                 #family ff = SOME "Inter"
                 andalso List.length (#src ff) = 2
                 andalso #weight ff = SOME "400"
                 andalso #style ff = SOME "normal"
                 andalso Option.isSome (#unicodeRange ff)
             | _ => false);
      check ("KeyframesRule parses stops and blocks",
             case List.nth (items, 4) of
               CssSheet.KeyframesRule {name = "pulse", blocks = [b1, b2]} =>
                 #stops b1 = ["from"] andalso #stops b2 = ["50%", "100%"]
             | _ => false);
      check ("SupportsRule parses nested StyleRule",
             case List.nth (items, 5) of
               CssSheet.SupportsRule {items = [CssSheet.StyleRule _], ...} => true
             | _ => false);
      check ("MediaRule parses nested StyleRule",
             case List.nth (items, 6) of
               CssSheet.MediaRule {items = [CssSheet.StyleRule _], ...} => true
             | _ => false);
      check ("StyleRule keeps !important",
             case List.nth (items, 7) of
               CssSheet.StyleRule {declarations = [d], ...} => #important d
             | _ => false);
      check ("toString and pretty preserve item count",
             List.length rt1 = 8 andalso List.length rt2 = 8)
    end

  val tests =
    Test.describe "css/media"
      [Test.it "media-types-and-boolean-algebra" testMediaTypesAndBooleanAlgebra,
       Test.it "media-features-and-ranges" testMediaFeaturesAndRanges,
       Test.it "structured-sheet" testStructuredSheet]
end

structure CssMediaAndSheetTestsMain =
  Main (struct val name = "css/media" val tests = CssMediaAndSheetTests.tests end)
val () = CssMediaAndSheetTestsMain.main ()
