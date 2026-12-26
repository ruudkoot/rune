(* libraries: test/unit color image font viz plot astro astro/io astro/healpix astro/plot *)
(* Unit tests for AstroImage and AstroPlot. *)
structure AstroPlotTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.AstroError e => Expect.fail (AstroError.format e)

  fun makeSyntheticSkyImage () : FitsArray.t =
    FitsArray.fromReals2d {width = 64, height = 64, bitpix = FitsArray.F64} (fn (x, y) =>
      let
        val fx = Real.fromInt x - 32.0
        val fy = Real.fromInt y - 32.0
        val r2 = fx * fx + fy * fy
      in
        10.0 + 1000.0 * Math.exp (~0.08 * r2) + 0.05 * Real.fromInt ((x + y) mod 7)
      end)

  fun testAstroImage () =
    let
      val imgArr = makeSyntheticSkyImage ()
      val intervals = [
        AstroImage.MinMax,
        AstroImage.Percentile 99.0,
        AstroImage.AsymmetricPercentile {lowPct = 5.0, highPct = 99.5},
        AstroImage.ZScale {contrast = 0.25, nSamples = 500},
        AstroImage.Manual {vmin = 10.0, vmax = 500.0}
      ]
      val ivOk =
        List.all (fn iv =>
          let val {vmin, vmax} = AstroImage.computeInterval (iv, imgArr)
          in Real.isFinite vmin andalso Real.isFinite vmax andalso vmax >= vmin end) intervals

      val stretches = [
        AstroImage.Linear,
        AstroImage.Sqrt,
        AstroImage.Squared,
        AstroImage.Log {a = 1000.0},
        AstroImage.Asinh {a = 0.1},
        AstroImage.Sinh {a = 2.0},
        AstroImage.Power {exponent = 0.5},
        AstroImage.HistEq {bins = 64}
      ]
      val stretchOk =
        List.all (fn st =>
          let
            val cfg : AstroImage.render_config = {
              interval = AstroImage.Percentile 99.5,
              stretch = st,
              palette = ColorPalette.magma,
              invertPalette = false,
              nanColor = Color.black,
              flipY = true
            }
            val im = AstroImage.toImage cfg imgArr
          in
            Image.width im = 64 andalso Image.height im = 64
          end) stretches

      val rBand = imgArr
      val gBand = FitsArray.fromReals2d {width = 64, height = 64, bitpix = FitsArray.F64} (fn (x, y) =>
        10.0 + 800.0 * Math.exp (~0.1 * Real.fromInt ((x - 30) * (x - 30) + (y - 34) * (y - 34))))
      val bBand = FitsArray.fromReals2d {width = 64, height = 64, bitpix = FitsArray.F64} (fn (x, y) =>
        10.0 + 1200.0 * Math.exp (~0.12 * Real.fromInt ((x - 34) * (x - 34) + (y - 30) * (y - 30))))
      val rgbImg = AstroImage.luptonRgb {
        minimum = (10.0, 10.0, 10.0),
        stretch = 5.0,
        q = 8.0,
        flipY = true
      } {red = rBand, green = gBand, blue = bBand}
      val (rPx, gPx, bPx, _) = Image.getRgba8 (rgbImg, 32, 32)
      val defCfg = AstroImage.defaultRenderConfig
      val defImg = AstroImage.toImage defCfg imgArr
    in
      check ("all 5 intervals finite and ordered", ivOk);
      check ("all 8 stretches produce 64x64 Image.t", stretchOk);
      check ("luptonRgb produces bright 64x64 RGB composite",
        Image.width rgbImg = 64 andalso Image.height rgbImg = 64
        andalso Word8.toInt rPx > 50 andalso Word8.toInt gPx > 50 andalso Word8.toInt bPx > 50
        andalso Image.width defImg = 64
        andalso List.length AstroImage.grayscalePalette >= 2)
    end

  fun testAstroPlot () =
    let
      val book = FontBook.default ()
      val imgArr = makeSyntheticSkyImage ()
      val w = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (32.0, 32.0),
        crvalDeg = (180.0, 30.0),
        cdMatrix = ((~0.01, 0.0), (0.0, 0.01)),
        distortion = Wcs.NoDistortion
      }
      val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT

      val wcsPanel = AstroPlot.wcsImagePanel {
        sizePt = (360.0, 300.0),
        title = SOME "WCS Finder",
        imageConfig = AstroImage.defaultRenderConfig,
        gridFrameOpt = NONE,
        showGraticule = true,
        graticuleColor = Color.white,
        showCompass = true,
        scaleBarArcsec = SOME 60.0,
        apertures = [AstroPhot.CircleAp {x = 32.0, y = 32.0, r = 6.0}],
        regions = AstroVo.parseDs9Regions "icrs\ncircle(180.0, 30.0, 0.1)",
        matchedStars = []
      } {image = imgArr, wcs = w, obsCtx = obsCtx}
      val wcsScene = VizFigure.toDraw book (VizFigure.single wcsPanel)
      val wcsImg = VizFigure.toImage (book, {dpi = 72.0, supersample = 1}) (VizFigure.single wcsPanel)

      (* HEALPix all 5 projections *)
      val nside = Int64.fromInt 4
      val npix = Word64.toInt (Healpix.nsideToNpix nside)
      val hmap = Vector.tabulate (npix, fn i =>
        let val v = Healpix.pix2vec (Healpix.Ring, nside) (Word64.fromInt i)
        in #x v + 0.5 * #z v end)
      val moc = AstroMoc.smocFromCone {
        order = 2,
        lon = AstroConst.deg 180.0,
        lat = AstroConst.deg 20.0,
        radius = AstroConst.deg 15.0
      }
      val projs = [
        AstroPlot.SkyMollweide,
        AstroPlot.SkyAitoff,
        AstroPlot.SkyHammer,
        AstroPlot.SkyOrthographic {centerLonDeg = 180.0, centerLatDeg = 20.0},
        AstroPlot.SkyGnomonic {centerLonDeg = 180.0, centerLatDeg = 20.0, fovDeg = 60.0}
      ]
      val defSky = AstroPlot.defaultAllSkyConfig
      val projOk =
        List.all (fn pr =>
          let
            val cfg : AstroPlot.allsky_config = {
              sizePt = #sizePt defSky,
              title = SOME "Sky Map",
              projection = pr,
              palette = #palette defSky,
              stretch = #stretch defSky,
              vminOpt = NONE,
              vmaxOpt = NONE,
              showGraticule = true,
              showColorbar = true,
              unitLabel = SOME "K"
            }
            val p = AstroPlot.healpixPanel cfg {
              ordering = Healpix.Ring,
              nside = nside,
              values = hmap,
              mocOverlays = [(moc, Color.fromSrgb {r = 1.0, g = 0.0, b = 0.0, a = 1.0})],
              scatterPoints = [(AstroFrame.icrsDeg (180.0, 20.0), Color.white)]
            }
            val sc = VizFigure.toDraw book (VizFigure.single p)
          in
            #widthPt sc > 0.0 andalso #heightPt sc > 0.0
          end) projs

      val mocPan = AstroPlot.mocPanel defSky [("Survey", moc, Color.fromSrgb {r = 0.0, g = 0.0, b = 1.0, a = 1.0})]
      val mocScene = VizFigure.toDraw book (VizFigure.single mocPan)

      (* All 5 Plot.plot2d charts *)
      val pHr = AstroPlot.hrDiagram {
        colorIndex = Vector.fromList [0.0, 0.5, 1.0, 1.5],
        absMag = Vector.fromList [0.5, 4.8, 7.2, 10.5],
        title = "HR Diagram",
        xLabel = "B - V",
        yLabel = "M_V"
      }
      val pSed = AstroPlot.sedPlot {
        wavelengthAngstrom = Vector.fromList [3500.0, 5500.0, 8000.0, 12000.0],
        flux = Vector.fromList [1.0e~14, 2.2e~14, 1.5e~14, 0.8e~14],
        fluxErrOpt = SOME (Vector.fromList [0.1e~14, 0.2e~14, 0.1e~14, 0.1e~14]),
        title = "SED"
      }
      val pLc = AstroPlot.lightCurvePlot {
        mjd = Vector.fromList [60000.0, 60000.1, 60000.2, 60000.3],
        mag = Vector.fromList [14.2, 14.5, 14.1, 14.4],
        magErrOpt = SOME (Vector.fromList [0.05, 0.06, 0.04, 0.05]),
        invertMag = true,
        title = "Light Curve"
      }
      val pCl = AstroPlot.powerSpectrumPlot {
        cl = Vector.fromList [1.0, 0.5, 0.25, 0.12, 0.08],
        scaleDl = true,
        title = "Power Spectrum"
      }
      val loc = AstroFrame.makeLocation {lonDeg = ~70.7366, latDeg = ~30.2407, heightM = 2737.0}
      val nightCtx : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2024-06-15T04:00:00.000",
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000B
      }
      val pVis = AstroPlot.skyVisibilityPlot {
        obsCtx = nightCtx,
        targets = [("TargetA", AstroFrame.icrsDeg (240.0, ~30.0))],
        start = AstroTime.fromIsoUtc "2024-06-15T00:00:00.000",
        stop = AstroTime.fromIsoUtc "2024-06-15T10:00:00.000",
        samples = 15
      }
      val charts = [pHr, pSed, pLc, pCl, pVis]
      val chartsOk =
        List.all (fn ch =>
          let val sc = Plot.toDraw book (Plot.single ch)
          in #widthPt sc > 0.0 andalso #heightPt sc > 0.0 end) charts
      val visImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) (Plot.single pHr)
    in
      check ("wcsImagePanel renders to Draw.scene and Image.t",
        #widthPt wcsScene > 300.0 andalso Image.width wcsImg > 200 andalso Image.height wcsImg > 150);
      check ("healpixPanel across all 5 projections and mocPanel",
        projOk andalso #widthPt mocScene > 300.0);
      check ("all 5 Plot.plot2d charts render to Draw.scene and Image.t",
        chartsOk andalso Image.width visImg > 100 andalso Image.height visImg > 100)
    end

  val tests =
    Test.describe "astro/plot"
      [Test.it "astro-image" (fn () => wrapDiag testAstroImage),
       Test.it "astro-plot" (fn () => wrapDiag testAstroPlot)]
end

structure AstroPlotTestsMain =
  Main (struct val name = "astro/plot" val tests = AstroPlotTests.tests end)
val () = AstroPlotTestsMain.main ()
