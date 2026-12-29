(* libraries: test/unit color image font viz plot astro astro/io astro/healpix astro/plot *)
(* Unit tests for AstroImage and AstroPlot. *)
structure AstroPlotTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.Error e => Expect.fail (AstroError.format e)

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

  fun raisesAstroCode (expectedCode : AstroError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle AstroError.Error {code, ...} => code = expectedCode

  fun testAstroImageHardening () =
    let
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0

      (* 1. Constant all-zero image across all intervals and stretches *)
      val zeroArr = FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F64} (fn _ => 0.0)
      val constArr = FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F64} (fn _ => 42.0)
      val allIvs = [
        AstroImage.MinMax,
        AstroImage.Percentile 95.0,
        AstroImage.AsymmetricPercentile {lowPct = 10.0, highPct = 90.0},
        AstroImage.ZScale {contrast = 0.25, nSamples = 100},
        AstroImage.Manual {vmin = 0.0, vmax = 0.0}
      ]
      val allStretches = [
        AstroImage.Linear,
        AstroImage.Sqrt,
        AstroImage.Squared,
        AstroImage.Log {a = 1000.0},
        AstroImage.Log {a = 1.0e~20},
        AstroImage.Asinh {a = 0.1},
        AstroImage.Asinh {a = 1.0e20},
        AstroImage.Asinh {a = 1.0e~200},
        AstroImage.Sinh {a = 2.0},
        AstroImage.Sinh {a = 1.0e20},
        AstroImage.Sinh {a = 1.0e~4},
        AstroImage.Power {exponent = 0.5},
        AstroImage.HistEq {bins = 32}
      ]
      val constIvOk =
        List.all (fn iv =>
          let
            val {vmin, vmax} = AstroImage.computeInterval (iv, zeroArr)
            val {vmin = c0, vmax = c1} = AstroImage.computeInterval (iv, constArr)
          in
            Real.isFinite vmin andalso Real.isFinite vmax andalso vmax >= vmin
            andalso Real.isFinite c0 andalso Real.isFinite c1 andalso c1 >= c0
          end) allIvs

      val constStretchOk =
        List.all (fn st =>
          let
            val cfg : AstroImage.render_config = {
              interval = AstroImage.MinMax,
              stretch = st,
              palette = AstroImage.grayscalePalette,
              invertPalette = false,
              nanColor = Color.fromRgb8 (10, 20, 30),
              flipY = true
            }
            val im0 = AstroImage.toImage cfg zeroArr
            val imC = AstroImage.toImage cfg constArr
          in
            Image.width im0 = 16 andalso Image.height im0 = 16
            andalso Image.width imC = 16 andalso Image.height imC = 16
          end) allStretches

      (* 2. Extreme stretch parameters on gradient image must preserve mid-tone (not 0/0 -> 0) *)
      val gradArr = FitsArray.fromReals2d {width = 32, height = 8, bitpix = FitsArray.F64} (fn (x, _) =>
        Real.fromInt x / 31.0)
      fun midByte st =
        let
          val im = AstroImage.toImage {
            interval = AstroImage.Manual {vmin = 0.0, vmax = 1.0},
            stretch = st,
            palette = AstroImage.grayscalePalette,
            invertPalette = false,
            nanColor = Color.black,
            flipY = false
          } gradArr
          val (r, _, _, _) = Image.getRgba8 (im, 16, 4)
        in Word8.toInt r end
      val extremeStretchMidOk =
        midByte (AstroImage.Log {a = 1.0e~20}) > 80
        andalso midByte (AstroImage.Asinh {a = 1.0e20}) > 80
        andalso midByte (AstroImage.Asinh {a = 1.0e~200}) > 200
        andalso midByte (AstroImage.Sinh {a = 1.0e20}) > 80

      (* 3. All-NaN image: computeInterval raises MissingData, toImage fills nanColor *)
      val nanArr = FitsArray.fromReals2d {width = 8, height = 8, bitpix = FitsArray.F64} (fn _ => nan)
      val nanMissingOk =
        raisesAstroCode AstroError.MissingData (fn () => AstroImage.computeInterval (AstroImage.MinMax, nanArr))
        andalso raisesAstroCode AstroError.MissingData (fn () =>
          AstroImage.computeInterval (AstroImage.ZScale {contrast = 0.25, nSamples = 64}, nanArr))
      val nanImg = AstroImage.toImage {
        interval = AstroImage.ZScale {contrast = 0.25, nSamples = 64},
        stretch = AstroImage.Asinh {a = 0.1},
        palette = AstroImage.grayscalePalette,
        invertPalette = false,
        nanColor = Color.fromRgb8 (11, 22, 33),
        flipY = true
      } nanArr
      val (nr, ng, nb, _) = Image.getRgba8 (nanImg, 3, 3)

      (* 4. Extreme finite range (~1e308 .. +1e308) and tiny subnormal range (0 .. 1e~315) *)
      val hugeArr = FitsArray.fromReals2d {width = 16, height = 8, bitpix = FitsArray.F64} (fn (x, _) =>
        if x < 5 then ~1.0e308 else if x < 11 then 0.0 else 1.0e308)
      val hugeIv = AstroImage.computeInterval (AstroImage.ZScale {contrast = 0.25, nSamples = 128}, hugeArr)
      val hugeImg = AstroImage.toImage {
        interval = AstroImage.MinMax,
        stretch = AstroImage.Linear,
        palette = AstroImage.grayscalePalette,
        invertPalette = false,
        nanColor = Color.black,
        flipY = false
      } hugeArr
      val (hrMid, _, _, _) = Image.getRgba8 (hugeImg, 8, 4)

      val tinyArr = FitsArray.fromReals2d {width = 16, height = 4, bitpix = FitsArray.F64} (fn (x, _) =>
        Real.fromInt x * 1.0e~316)
      val tinyImg = AstroImage.toImage {
        interval = AstroImage.MinMax,
        stretch = AstroImage.Linear,
        palette = AstroImage.grayscalePalette,
        invertPalette = false,
        nanColor = Color.black,
        flipY = false
      } tinyArr
      val (trLo, _, _, _) = Image.getRgba8 (tinyImg, 0, 0)
      val (trHi, _, _, _) = Image.getRgba8 (tinyImg, 15, 0)

      (* 5. Thin strip image ZScale sampling covers full width and both rows *)
      val stripArr = FitsArray.fromReals2d {width = 400, height = 2, bitpix = FitsArray.F64} (fn (x, y) =>
        Real.fromInt x + 100.0 * Real.fromInt y)
      val stripIv = AstroImage.computeInterval (AstroImage.ZScale {contrast = 0.25, nSamples = 100}, stripArr)

      (* 6. HistEq bins DoS limit *)
      val histLimitOk = raisesAstroCode AstroError.LimitExceeded (fn () =>
        AstroImage.toImage {
          interval = AstroImage.MinMax,
          stretch = AstroImage.HistEq {bins = 2000000},
          palette = AstroImage.grayscalePalette,
          invertPalette = false,
          nanColor = Color.black,
          flipY = true
        } gradArr)

      (* 7. Lupton RGB extreme overflow, faint flux, q=0, and NaN/Inf pixels *)
      val rHuge = FitsArray.fromReals2d {width = 4, height = 1, bitpix = FitsArray.F64} (fn (x, _) =>
        case x of 0 => 1.0e308 | 1 => 1.0e~20 | 2 => nan | _ => posInf)
      val gHuge = FitsArray.fromReals2d {width = 4, height = 1, bitpix = FitsArray.F64} (fn (x, _) =>
        case x of 0 => 0.0 | 1 => 1.0e~20 | 2 => 10.0 | _ => negInf)
      val bHuge = FitsArray.fromReals2d {width = 4, height = 1, bitpix = FitsArray.F64} (fn (x, _) =>
        case x of 0 => ~1.0e308 | 1 => 1.0e~20 | 2 => 10.0 | _ => 10.0)
      val lupImg = AstroImage.luptonRgb {
        minimum = (~1.0e308, ~1.0e308, ~1.0e308),
        stretch = 5.0,
        q = 8.0,
        flipY = false
      } {red = rHuge, green = gHuge, blue = bHuge}
      val (lr0, lg0, lb0, _) = Image.getRgba8 (lupImg, 0, 0)
      val (lr2, lg2, lb2, _) = Image.getRgba8 (lupImg, 2, 0)
      val (lr3, lg3, lb3, _) = Image.getRgba8 (lupImg, 3, 0)
    in
      check ("constant/zero images finite across all intervals and stretches",
        constIvOk andalso constStretchOk);
      check ("extreme Log/Asinh/Sinh parameters preserve mid-tone without 0/0 NaN",
        extremeStretchMidOk);
      check ("all-NaN image raises MissingData in computeInterval and fills nanColor in toImage",
        nanMissingOk andalso Word8.toInt nr = 11 andalso Word8.toInt ng = 22 andalso Word8.toInt nb = 33);
      check ("extreme ~1e308..+1e308 and subnormal 1e~316 ranges stretch without overflow or NaN",
        Real.isFinite (#vmin hugeIv) andalso Real.isFinite (#vmax hugeIv)
        andalso Word8.toInt hrMid > 80 andalso Word8.toInt hrMid < 180
        andalso Word8.toInt trLo = 0 andalso Word8.toInt trHi = 255);
      check ("thin strip 400x2 ZScale covers both rows and full width",
        Real.isFinite (#vmin stripIv) andalso Real.isFinite (#vmax stripIv) andalso #vmax stripIv > 200.0);
      check ("HistEq excessive bins raises LimitExceeded", histLimitOk);
      check ("luptonRgb preserves hue on overflow and renders NaN/Inf pixels black",
        Word8.toInt lr0 = 255 andalso Word8.toInt lg0 > 80 andalso Word8.toInt lb0 = 0
        andalso Word8.toInt lr2 = 0 andalso Word8.toInt lg2 = 0 andalso Word8.toInt lb2 = 0
        andalso Word8.toInt lr3 = 0 andalso Word8.toInt lg3 = 0 andalso Word8.toInt lb3 = 0)
    end

  fun testAstroPlotHardening () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0

      (* 1. HEALPix: OOM nside bound, mismatched values, inverted vmin/vmax, invalid stretch *)
      val defSky = AstroPlot.defaultAllSkyConfig
      val oomOk = raisesAstroCode AstroError.LimitExceeded (fn () =>
        AstroPlot.healpixPanel defSky {
          ordering = Healpix.Ring,
          nside = Int64.fromInt 1048576,
          values = Vector.fromList [],
          mocOverlays = [],
          scatterPoints = []
        })
      val badLenOk = raisesAstroCode AstroError.InvalidArgument (fn () =>
        AstroPlot.healpixPanel defSky {
          ordering = Healpix.Ring,
          nside = Int64.fromInt 2,
          values = Vector.fromList [1.0, 2.0],
          mocOverlays = [],
          scatterPoints = []
        })
      val badRangeOk = raisesAstroCode AstroError.InvalidArgument (fn () =>
        AstroPlot.healpixPanel {
          sizePt = #sizePt defSky,
          title = NONE,
          projection = AstroPlot.SkyMollweide,
          palette = #palette defSky,
          stretch = AstroImage.Linear,
          vminOpt = SOME 10.0,
          vmaxOpt = SOME 2.0,
          showGraticule = true,
          showColorbar = true,
          unitLabel = NONE
        } {
          ordering = Healpix.Ring,
          nside = Int64.fromInt 1,
          values = Vector.tabulate (12, Real.fromInt),
          mocOverlays = [],
          scatterPoints = []
        })
      val badStretchOk = raisesAstroCode AstroError.InvalidArgument (fn () =>
        AstroPlot.healpixPanel {
          sizePt = #sizePt defSky,
          title = NONE,
          projection = AstroPlot.SkyMollweide,
          palette = #palette defSky,
          stretch = AstroImage.Asinh {a = ~0.5},
          vminOpt = NONE,
          vmaxOpt = NONE,
          showGraticule = false,
          showColorbar = false,
          unitLabel = NONE
        } {
          ordering = Healpix.Ring,
          nside = Int64.fromInt 1,
          values = Vector.tabulate (12, Real.fromInt),
          mocOverlays = [],
          scatterPoints = []
        })

      (* 2. Polar + antimeridian MOC overlays, extreme sky scatter coords, all-UNSEEN/constant/HistEq maps *)
      val badProjOk =
        raisesAstroCode AstroError.InvalidArgument (fn () =>
          AstroPlot.mocPanel {
            sizePt = #sizePt defSky,
            title = NONE,
            projection = AstroPlot.SkyOrthographic {centerLonDeg = nan, centerLatDeg = 0.0},
            palette = #palette defSky,
            stretch = AstroImage.Linear,
            vminOpt = NONE,
            vmaxOpt = NONE,
            showGraticule = false,
            showColorbar = false,
            unitLabel = NONE
          } [])
        andalso raisesAstroCode AstroError.InvalidArgument (fn () =>
          AstroPlot.mocPanel {
            sizePt = #sizePt defSky,
            title = NONE,
            projection = AstroPlot.SkyGnomonic {centerLonDeg = 0.0, centerLatDeg = 0.0, fovDeg = nan},
            palette = #palette defSky,
            stretch = AstroImage.Linear,
            vminOpt = NONE,
            vmaxOpt = NONE,
            showGraticule = false,
            showColorbar = false,
            unitLabel = NONE
          } [])
      val polarAntimeridianMoc = AstroMoc.smocFromCone {
        order = 2,
        lon = AstroConst.deg 180.0,
        lat = AstroConst.deg 86.0,
        radius = AstroConst.deg 8.0
      }
      val edgeScatter : (AstroFrame.sky_coord * Color.t) list = [
        (AstroFrame.icrsDeg (180.0, 89.9999), Color.white),
        (AstroFrame.icrsDeg (180.0, ~89.9999), Color.white),
        (AstroFrame.icrsDeg (180.0, 90.0), Color.white),
        (AstroFrame.icrsDeg (0.0, ~90.0), Color.white),
        (AstroFrame.icrsDeg (359.9999, 0.0), Color.white)
      ]
      val unseenMap = Vector.tabulate (12, fn _ => Healpix.unseen)
      val constMap = Vector.tabulate (12, fn _ => 0.0)
      val gradMap = Vector.tabulate (12, Real.fromInt)
      val edgeProjs = [
        AstroPlot.SkyMollweide,
        AstroPlot.SkyAitoff,
        AstroPlot.SkyHammer,
        AstroPlot.SkyOrthographic {centerLonDeg = 180.0, centerLatDeg = 89.0},
        AstroPlot.SkyGnomonic {centerLonDeg = 180.0, centerLatDeg = 89.0, fovDeg = 2.0}
      ]
      val edgeSkyOk =
        badProjOk andalso
        List.all (fn pr =>
          let
            val cfg : AstroPlot.allsky_config = {
              sizePt = (360.0, 200.0),
              title = SOME "Edge Sky",
              projection = pr,
              palette = ColorPalette.viridis,
              stretch = AstroImage.HistEq {bins = 16},
              vminOpt = NONE,
              vmaxOpt = NONE,
              showGraticule = true,
              showColorbar = true,
              unitLabel = NONE
            }
            val p1 = AstroPlot.healpixPanel cfg {
              ordering = Healpix.Ring,
              nside = Int64.fromInt 1,
              values = unseenMap,
              mocOverlays = [(polarAntimeridianMoc, Color.white)],
              scatterPoints = edgeScatter
            }
            val p2 = AstroPlot.healpixPanel cfg {
              ordering = Healpix.Ring,
              nside = Int64.fromInt 1,
              values = constMap,
              mocOverlays = [],
              scatterPoints = edgeScatter
            }
            val p3 = AstroPlot.healpixPanel cfg {
              ordering = Healpix.Ring,
              nside = Int64.fromInt 1,
              values = gradMap,
              mocOverlays = [(polarAntimeridianMoc, Color.white)],
              scatterPoints = edgeScatter
            }
            val sc1 = VizFigure.toDraw book (VizFigure.single p1)
            val sc2 = VizFigure.toDraw book (VizFigure.single p2)
            val sc3 = VizFigure.toDraw book (VizFigure.single p3)
          in
            #widthPt sc1 > 0.0 andalso #widthPt sc2 > 0.0 andalso #widthPt sc3 > 0.0
          end) edgeProjs

      (* 2b. WCS panel with NaN/negative apertures and invalid sizePt *)
      val wEdge = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (16.0, 16.0),
        crvalDeg = (180.0, 30.0),
        cdMatrix = ((~0.01, 0.0), (0.0, 0.01)),
        distortion = Wcs.NoDistortion
      }
      val smallSky = FitsArray.fromReals2d {width = 32, height = 32, bitpix = FitsArray.F64} (fn (x, y) =>
        Real.fromInt (x + y))
      val wcsEdgePanel = AstroPlot.wcsImagePanel {
        sizePt = (nan, ~10.0),
        title = NONE,
        imageConfig = AstroImage.defaultRenderConfig,
        gridFrameOpt = NONE,
        showGraticule = true,
        graticuleColor = Color.white,
        showCompass = true,
        scaleBarArcsec = SOME nan,
        apertures = [
          AstroPhot.CircleAp {x = nan, y = 10.0, r = 5.0},
          AstroPhot.CircleAp {x = 16.0, y = 16.0, r = ~2.0},
          AstroPhot.EllipseAp {x = 16.0, y = 16.0, a = 4.0, b = nan, thetaRad = 0.0}
        ],
        regions = [],
        matchedStars = []
      } {image = smallSky, wcs = wEdge, obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT}
      val scWcsEdge = VizFigure.toDraw book (VizFigure.single wcsEdgePanel)

      (* 3. HR diagram inverted Y-axis verification + NaN filtering *)
      val pHr = AstroPlot.hrDiagram {
        colorIndex = Vector.fromList [0.0, nan, 1.5],
        absMag = Vector.fromList [~2.0, 5.0, 12.0],
        title = "HR Check",
        xLabel = "B-V",
        yLabel = "M_V"
      }
      val cfHr = Plot.compile book (Plot.single pHr)
      val pvHr = Vector.sub (#panels2d cfHr, 0)
      val ptBright = #dataToScreen pvHr (0.0, ~2.0)
      val ptFaint = #dataToScreen pvHr (1.5, 12.0)
      val hrInvertedOk = #y ptBright < #y ptFaint

      (* 4. LightCurve with NaN MJD / NaN mag / NaN err does not crash (IEEEReal.Unordered regression) *)
      val pLcNan = AstroPlot.lightCurvePlot {
        mjd = Vector.fromList [60000.3, nan, 60000.1, posInf, 60000.2],
        mag = Vector.fromList [14.4, 14.2, nan, 14.5, 14.1],
        magErrOpt = SOME (Vector.fromList [0.05, nan, 0.04, posInf, 0.03]),
        invertMag = true,
        title = "LC NaN Safe"
      }
      val scLcNan = Plot.toDraw book (Plot.single pLcNan)

      (* 5. SED and power spectrum with empty / non-positive / NaN / huge bins *)
      val pSedEmpty = AstroPlot.sedPlot {
        wavelengthAngstrom = Vector.fromList [~100.0, 0.0, nan],
        flux = Vector.fromList [1.0, ~2.0, nan],
        fluxErrOpt = SOME (Vector.fromList [1.0e308, nan, 0.1]),
        title = "SED Empty"
      }
      val pClEdge = AstroPlot.powerSpectrumPlot {
        cl = Vector.fromList [nan, ~0.5, 0.0, posInf, 1.0],
        scaleDl = true,
        title = "Cl Edge"
      }
      val scSedEmpty = Plot.toDraw book (Plot.single pSedEmpty)
      val scClEdge = Plot.toDraw book (Plot.single pClEdge)

      (* 6. skyVisibilityPlot: OOM samples cap + coarse twilight interpolation *)
      val loc = AstroFrame.makeLocation {lonDeg = ~70.7366, latDeg = ~30.2407, heightM = 2737.0}
      val nightCtx : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2024-06-15T04:00:00.000",
        timeCtx = AstroTime.defaultContext,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000B
      }
      val visCapOk = raisesAstroCode AstroError.LimitExceeded (fn () =>
        AstroPlot.skyVisibilityPlot {
          obsCtx = nightCtx,
          targets = [],
          start = AstroTime.fromIsoUtc "2024-06-15T00:00:00.000",
          stop = AstroTime.fromIsoUtc "2024-06-15T10:00:00.000",
          samples = 200000
        })
      val visCoarse = AstroPlot.skyVisibilityPlot {
        obsCtx = nightCtx,
        targets = [("T1", AstroFrame.icrsDeg (240.0, ~30.0)), ("T2", AstroFrame.icrsDeg (260.0, ~10.0))],
        start = AstroTime.fromIsoUtc "2024-06-14T21:00:00.000",
        stop = AstroTime.fromIsoUtc "2024-06-15T12:00:00.000",
        samples = 8
      }
      val scVisCoarse = Plot.toDraw book (Plot.single visCoarse)
    in
      check ("healpixPanel enforces nside OOM limit, length check, vmin<=vmax, and stretch validation",
        oomOk andalso badLenOk andalso badRangeOk andalso badStretchOk);
      check ("all 5 projections and WCS panel handle poles, antimeridian MOCs, NaN inputs, and HistEq",
        edgeSkyOk andalso #widthPt scWcsEdge > 300.0 andalso #heightPt scWcsEdge > 200.0);
      check ("hrDiagram has inverted magnitude Y-axis (brighter above fainter) and filters NaN",
        hrInvertedOk);
      check ("lightCurvePlot filters NaN/Inf MJD and mag without IEEEReal.Unordered",
        #widthPt scLcNan > 0.0 andalso #heightPt scLcNan > 0.0);
      check ("sedPlot and powerSpectrumPlot handle empty/non-positive/NaN/Inf inputs cleanly",
        #widthPt scSedEmpty > 0.0 andalso #widthPt scClEdge > 0.0);
      check ("skyVisibilityPlot enforces sample cap and renders coarse twilight bands cleanly",
        visCapOk andalso #widthPt scVisCoarse > 0.0)
    end

  val tests =
    Test.describe "astro/plot"
      [Test.it "astro-image" (fn () => wrapDiag testAstroImage),
       Test.it "astro-plot" (fn () => wrapDiag testAstroPlot),
       Test.it "astro-image-hardening" (fn () => wrapDiag testAstroImageHardening),
       Test.it "astro-plot-hardening" (fn () => wrapDiag testAstroPlotHardening)]
end

structure AstroPlotTestsMain =
  Main (struct val name = "astro/plot" val tests = AstroPlotTests.tests end)
val () = AstroPlotTestsMain.main ()
