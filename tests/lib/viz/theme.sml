(* libraries: test/unit color font viz *)
(* Unit tests for VizTheme: all 7 curated base presets, Latin Modern typography,
   WCAG AA/AAA foreground-on-surface contrast, categorical palettes, and colormaps. *)
structure VizThemeTests =
struct
  val check = Expect.that
  structure T = VizTheme

  fun testAllSevenPresets () =
    let
      val presets = [
        ("publication", T.publication),
        ("classic", T.classic),
        ("minimal", T.minimal),
        ("ggplotGray", T.ggplotGray),
        ("dark", T.dark),
        ("tufte", T.tufte),
        ("tikz", T.tikz)
      ]
    in
      check ("All 7 VizTheme presets have matching names, Latin Modern Math, high contrast, and full palettes",
        List.all (fn (expectedName, th : T.t) =>
          #name th = expectedName
          andalso #mathFamily (#typeface th) = "Latin Modern Math"
          andalso #scaleMathToExHeight (#typeface th)
          andalso Color.contrastRatio (#surface th, #foreground th) >= 7.0
          andalso Color.contrastRatio (#background th, #foreground th) >= 7.0
          andalso Vector.length (#palette th) >= 8
          andalso List.length (#colormap th) >= 2
          andalso List.length (#divergingColormap th) >= 2
          andalso #titleSizePt th > #smallSizePt th) presets);
      check ("Dark preset has dark background/surface while light presets have bright backgrounds",
        Color.luminance (#background T.dark) < 0.05
        andalso Color.luminance (#surface T.dark) < 0.05
        andalso Color.luminance (#background T.publication) > 0.95
        andalso Color.luminance (#surface T.ggplotGray) < Color.luminance (#background T.ggplotGray)
        andalso Color.luminance (#background T.tikz) > 0.95)
    end

  val tests =
    Test.describe "viz/theme"
      [Test.it "all-seven-presets" testAllSevenPresets]
end

structure VizThemeTestsMain =
  Main (struct val name = "viz/theme" val tests = VizThemeTests.tests end)
val () = VizThemeTestsMain.main ()
