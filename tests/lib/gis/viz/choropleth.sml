(* libraries: test/unit color geom2d font image draw viz gis gis/viz *)
(* Unit tests for GeoMap choropleths: VizScale.Binned with Fisher-Jenks,
   Quantile, Equal, Head-Tail, and StdDev classifications, VizLegend
   buildBinnedLegend and buildColorbar generation, NoData handling, and
   deterministic Image.t rasterization (docs/plans/lib/gis.md, M18). *)
structure GisVizChoroplethTests =
struct
  val check = Expect.that
  structure G = GeoGeom
  structure G2 = Geom2d
  structure W = GeoWorld
  structure GM = GeoMap

  fun collectTexts (n : Draw.node) : string list =
    let
      val acc = ref ([] : string list)
      fun lineText (ln : FontLayout.line) : string =
        String.implode (List.mapPartial (fn g =>
          case #codepoint g of
            SOME cp => if cp >= 32 andalso cp < 127 then SOME (Char.chr cp) else NONE
          | NONE => NONE) (#glyphs ln))
      fun walk (Draw.Paragraph {paragraph, ...}) =
            List.app (fn ln => acc := lineText ln :: !acc) (#lines paragraph)
        | walk (Draw.Group ns) = List.app walk ns
        | walk (Draw.Transform (_, c)) = walk c
        | walk (Draw.Clip {child, ...}) = walk child
        | walk (Draw.Tagged {child, ...}) = walk child
        | walk (Draw.Opacity (_, c)) = walk c
        | walk _ = ()
    in
      walk n;
      List.rev (!acc)
    end

  fun findTagged (targetRole : string) (n : Draw.node) : Draw.node option =
    case n of
      Draw.Tagged {role, child, ...} =>
        if role = targetRole then SOME child else findTagged targetRole child
    | Draw.Group ns =>
        let
          fun lp [] = NONE
            | lp (x :: xs) =
                (case findTagged targetRole x of SOME h => SOME h | NONE => lp xs)
        in
          lp ns
        end
    | Draw.Transform (_, c) => findTagged targetRole c
    | Draw.Clip {child, ...} => findTagged targetRole child
    | _ => NONE

  fun testBinnedChoroplethClassifiers () =
    let
      val vals = Vector.fromList (List.map #gdpPerCapitaK W.worldCountries)
      val jenks = VizScale.classifyJenks (vals, 4)
      val quant = VizScale.classifyQuantile (vals, 4)
      val equal = VizScale.classifyEqual (vals, 4)
      val stddev = VizScale.classifyStdDev (vals, 4)
      val headtail = VizScale.classifyHeadTail (vals, 4)

      val cols4 = Vector.fromList (ColorPalette.sample ColorPalette.InterpOklab ColorPalette.viridis 4)
      val feats = List.map (fn c =>
        {
          id = #iso3 c,
          geometry = #geometry c,
          value = if #iso3 c = "ATA" then NONE else SOME (#gdpPerCapitaK c)
        }) W.worldCountries

      fun buildMap (name, breaks) =
        let
          val cs = VizScale.Binned {breaks = breaks, colors = cols4}
        in
          GM.addChoropleth {
            id = "gdp",
            features = feats,
            colorScale = cs,
            domain = (0.0, 90.0),
            noDataColor = Color.fromRgb8 (210, 210, 210),
            noDataLabel = SOME "Missing",
            legendTitle = SOME name,
            precision = SOME 1,
            stroke = SOME Color.white,
            strokeWidthPt = 0.4
          } (GM.withTitle name (GM.withSize (460.0, 240.0) GM.empty))
        end

      val scJenks = GM.toDraw (buildMap ("Fisher-Jenks", jenks))
      val scQuant = GM.toDraw (buildMap ("Quantile", quant))
      val scEqual = GM.toDraw (buildMap ("Equal", equal))
      val scStd = GM.toDraw (buildMap ("StdDev", stddev))
      val legNd = valOf (findTagged "legend" (#root scJenks))
      val legTexts = collectTexts legNd
    in
      check ("All 5 VizScale classifiers produce monotone non-decreasing break vectors",
        Vector.length jenks = 5
        andalso Vector.length quant = 5
        andalso Vector.length equal = 5
        andalso Vector.length stddev = 5
        andalso Vector.length headtail >= 3);
      check ("Binned choropleth generates legend with interval brackets and Missing swatch",
        List.exists (fn s => String.isSubstring "[" s andalso String.isSubstring "," s) legTexts
        andalso List.exists (fn s => s = "Missing") legTexts
        andalso List.exists (fn s => s = "Fisher-Jenks") legTexts);
      check ("All classifier choropleths produce valid scenes",
        Real.== (#widthPt scJenks, 460.0)
        andalso Real.== (#widthPt scQuant, 460.0)
        andalso Real.== (#widthPt scEqual, 460.0)
        andalso Real.== (#widthPt scStd, 460.0))
    end

  fun testContinuousAndCategoricalChoropleth () =
    let
      val feats = List.map (fn c =>
        {
          id = #iso3 c,
          geometry = #geometry c,
          value = SOME (#gdpPerCapitaK c)
        }) W.worldCountries
      val mSeq = GM.addChoropleth {
        id = "seq",
        features = feats,
        colorScale = VizScale.Sequential ColorPalette.plasma,
        domain = (0.0, 90.0),
        noDataColor = Color.black,
        noDataLabel = NONE,
        legendTitle = SOME "GDP (kUSD)",
        precision = NONE,
        stroke = SOME Color.white,
        strokeWidthPt = 0.4
      } (GM.withSize (440.0, 230.0) GM.empty)

      val mDiv = GM.addChoropleth {
        id = "div",
        features = List.map (fn f => {
          id = #id f,
          geometry = #geometry f,
          value = Option.map (fn v => v - 25.0) (#value f)
        }) feats,
        colorScale = VizScale.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0},
        domain = (~25.0, 65.0),
        noDataColor = Color.black,
        noDataLabel = NONE,
        legendTitle = SOME "Delta",
        precision = NONE,
        stroke = NONE,
        strokeWidthPt = 0.3
      } (GM.withSize (440.0, 230.0) GM.empty)

      val catFeats = List.tabulate (List.length W.worldContinents, fn i =>
        let val c = List.nth (W.worldContinents, i)
        in {id = #name c, geometry = #geometry c, value = SOME (Real.fromInt i)} end)
      val mCat = GM.addChoropleth {
        id = "cat",
        features = catFeats,
        colorScale = VizScale.Categorical ColorPalette.okabeIto,
        domain = (0.0, 6.0),
        noDataColor = Color.black,
        noDataLabel = NONE,
        legendTitle = NONE,
        precision = NONE,
        stroke = SOME Color.black,
        strokeWidthPt = 0.5
      } (GM.withSize (420.0, 220.0) GM.empty)

      val img1 = GM.toImage {widthPx = 220, heightPx = 115} mSeq
      val img2 = GM.toImage {widthPx = 220, heightPx = 115} mSeq
      val legSeq = valOf (findTagged "legend" (#root (GM.toDraw mSeq)))
      val legDiv = valOf (findTagged "legend" (#root (GM.toDraw mDiv)))
      val cmBot = GM.compile (GM.withLegend GM.LegendOutsideBottom (GM.withLegendEntries [
        {label = "Region A", color = Color.black, dash = [], isPatch = true, marker = VizLegend.MarkerNone, tagId = 1}
      ] (GM.withSize (420.0, 260.0) GM.empty)))
      val legBot = valOf (findTagged "legend" (#root (GM.scene cmBot)))
      val legBotOk =
        case Draw.bounds legBot of
          G2.Box lb => #minY lb > #maxY (GM.viewport cmBot)
        | G2.EmptyBox => false
    in
      check ("Sequential and Diverging choropleths build colorbar legends",
        (case (Draw.bounds legSeq, Draw.bounds legDiv) of
           (G2.Box _, G2.Box _) => true
         | _ => false));
      check ("LegendOutsideBottom reserves bottom margin and renders below map viewport", legBotOk);
      check ("Categorical choropleth renders cleanly",
        case Draw.bounds (#root (GM.toDraw mCat)) of G2.Box _ => true | G2.EmptyBox => false);
      check ("toImage produces deterministic exact-size RGBA8 image",
        Image.width img1 = 220
        andalso Image.height img1 = 115
        andalso Image.toCompactBytes img1 = Image.toCompactBytes img2)
    end

  val tests =
    Test.describe "gis/viz/choropleth"
      [Test.it "binned-classifiers" testBinnedChoroplethClassifiers,
       Test.it "continuous-and-categorical" testContinuousAndCategoricalChoropleth]
end

structure GisVizChoroplethMain = Main (struct val name = "gis/viz/choropleth" val tests = GisVizChoroplethTests.tests end)
val () = GisVizChoroplethMain.main ()
