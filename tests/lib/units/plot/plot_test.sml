(* libraries: test/unit units/plot units collections color geom2d font draw viz plot *)
(* Unit tests for W5d (`lib/units/plot`): `UnitPlot` unit-checked 2D plotting,
   axis label formatting, automatic unit conversions, GUM error bars,
   ribbons, adaptive functions, histograms, and `VizFigure.panel` export. *)
structure UnitsPlotTests =
struct
  val check = Expect.that

  fun isUnitErr expectedCode (UnitError.Error {code, ...}) = (code = expectedCode)
    | isUnitErr _ _ = false

  fun approx (a, b, tol) = Real.abs (a - b) <= tol

  fun testAxisFormattingAndLineScatter () =
    let
      val kmPerH = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      val mPerS = Unit.divOp (SiUnits.meter, SiUnits.second)
      val xAx = UnitPlot.axis {label = "Time", unit = SiUnits.second}
      val yAx = UnitPlot.axis {label = "Velocity", unit = mPerS}

      (* 1 min -> 60 s, 2 min -> 120 s; 36 km/h -> 10 m/s, 72 km/h -> 20 m/s *)
      val ts = QuantityVec.fromList ([1.0, 2.0], SiUnits.minute)
      val vs = QuantityVec.fromList ([36.0, 72.0], kmPerH)

      val lStyle : UnitPlot.series_style = {
        name = SOME "Speed",
        color = SOME (Color.fromRgb8 (30, 100, 200)),
        marker = Plot.MarkerSquare,
        lineWidthPt = SOME 1.8
      }
      val sStyle : UnitPlot.series_style = {
        name = SOME "Samples",
        color = NONE,
        marker = Plot.MarkerCircle,
        lineWidthPt = NONE
      }

      val up = UnitPlot.unitPlot2d {
        xAxis = xAx,
        yAxis = yAx,
        title = SOME "Kinematics",
        sizePt = SOME (360.0, 240.0),
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.line2d lStyle {x = ts, y = vs},
          UnitPlot.scatter2d sStyle {x = ts, y = vs}
        ]
      }
      val p2d = UnitPlot.toPlot2d up
      val cf = Plot.compile (FontBook.default ()) (Plot.single p2d)
      val pv = Vector.sub (#panels2d cf, 0)
      val (xLo, xHi) = #xLim pv
      val (yLo, yHi) = #yLim pv
      val hasLegend = Vector.exists (fn (_, h) =>
        case h of Plot.HitLegendItem {series = "Speed", ...} => true | _ => false) (#hits cf)
      val hasPoint = Vector.exists (fn (_, h) =>
        case h of Plot.HitPoint2d {series = "Samples", x, y, ...} =>
          approx (x, 60.0, 1.0e~6) andalso approx (y, 10.0, 1.0e~6)
        | _ => false) (#hits cf)
      val sc = #scene cf

      (* Empty symbol unit formats label alone without " ()" *)
      val noSymUnit = Unit.derived {
        name = "custom_plain",
        symbol = "",
        factor = Unit.factorOne,
        dim = Dimension.one
      }
      val noSymAx : UnitPlot.axis_spec = {
        label = "Index",
        unit = noSymUnit,
        fmtConfig = UnitFormat.defaultConfig
      }
      val emptySymPlot = UnitPlot.unitPlot2d {
        xAxis = noSymAx,
        yAxis = UnitPlot.axis {label = "Value", unit = Unit.dimensionless},
        title = NONE,
        sizePt = NONE,
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.line2d UnitPlot.defaultSeriesStyle {
            x = QuantityVec.fromList ([1.0, 2.0], noSymUnit),
            y = QuantityVec.fromList ([3.0, 4.0], Unit.dimensionless)
          }
        ]
      }
      val scEmptySym = Plot.toDraw (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d emptySymPlot))
    in
      check ("compiled 2D panel count = 1", Vector.length (#panels2d cf) = 1);
      check ("xLim encloses [60, 120] s", xLo <= 60.001 andalso xHi >= 119.999);
      check ("yLim encloses [10, 20] m/s", yLo <= 10.001 andalso yHi >= 19.999);
      check ("legend entry Speed present", hasLegend);
      check ("converted scatter hit (60 s, 10 m/s) present", hasPoint);
      check ("scene size matches sizePt (360, 240)",
        approx (#widthPt sc, 360.0, 1.0e~6) andalso approx (#heightPt sc, 240.0, 1.0e~6));
      check ("empty symbol axis plot renders cleanly",
        #widthPt scEmptySym > 0.0 andalso #heightPt scEmptySym > 0.0);
      check ("axis uses unicodeConfig",
        #style (#fmtConfig xAx) = UnitFormat.StyleUnicode)
    end

  fun testErrorBarsAndBands () =
    let
      (* X with non-zero uncertainty in ms -> displayed in s; Y in cm -> displayed in m *)
      val xUnc = Vector.fromList [
        UncertainQuantity.fromValUnc {value = 1000.0, stdUnc = 100.0, unit = SiUnits.millisecond, tag = SOME "t1"},
        UncertainQuantity.fromValUnc {value = 2000.0, stdUnc = 200.0, unit = SiUnits.millisecond, tag = SOME "t2"}
      ]
      val yUnc = Vector.fromList [
        UncertainQuantity.fromValUnc {value = 100.0, stdUnc = 5.0, unit = SiUnits.centimeter, tag = SOME "y1"},
        UncertainQuantity.fromValUnc {value = 200.0, stdUnc = 10.0, unit = SiUnits.centimeter, tag = SOME "y2"}
      ]
      val ebStyle : UnitPlot.series_style = {
        name = SOME "Measured",
        color = NONE,
        marker = Plot.MarkerDiamond,
        lineWidthPt = SOME 1.5
      }
      (* Vertical-only error bars (x exact) *)
      val xExact = Vector.fromList [
        UncertainQuantity.exact (1.0, SiUnits.second),
        UncertainQuantity.exact (2.0, SiUnits.second)
      ]
      val bandX = QuantityVec.fromList ([0.5, 2.5], SiUnits.second)
      val bandLo = QuantityVec.fromList ([50.0, 150.0], SiUnits.centimeter)
      val bandHi = QuantityVec.fromList ([1500.0, 2500.0], SiUnits.millimeter)

      val upBoth = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Time", unit = SiUnits.second},
        yAxis = UnitPlot.axis {label = "Distance", unit = SiUnits.meter},
        title = SOME "2-sigma Error Bars and Band",
        sizePt = SOME (340.0, 220.0),
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.band2d UnitPlot.defaultSeriesStyle {x = bandX, yLo = bandLo, yHi = bandHi},
          UnitPlot.errorBars2d ebStyle {x = xUnc, y = yUnc, k = 2.0},
          UnitPlot.errorBars2d UnitPlot.defaultSeriesStyle {x = xExact, y = yUnc, k = 1.0}
        ]
      }
      val cf = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d upBoth))
      val pv = Vector.sub (#panels2d cf, 0)
      val (xLo, xHi) = #xLim pv
      val (yLo, yHi) = #yLim pv
      val hasEbHit = Vector.exists (fn (_, h) =>
        case h of Plot.HitPoint2d {series = "Measured", x, y, ...} =>
          approx (x, 1.0, 1.0e~6) andalso approx (y, 1.0, 1.0e~6)
        | _ => false) (#hits cf)
    in
      (* t2 = 2.0 s +/- 2 * 0.2 s = [1.6, 2.4] s; bandX goes to 2.5 s; t1 = 1.0 - 0.2 = 0.8 s *)
      check ("xLim spans horizontal error bars and band", xLo <= 0.501 andalso xHi >= 2.499);
      (* bandLo = 0.5 m, bandHi = 2.5 m *)
      check ("yLim spans vertical error bars and band", yLo <= 0.501 andalso yHi >= 2.499);
      check ("errorBars2d center hit recorded in display units", hasEbHit)
    end

  fun testFun2dAndHistogram () =
    let
      val kmPerH = Unit.divOp (SiUnits.kilometer, SiUnits.hour)
      val mPerS = Unit.divOp (SiUnits.meter, SiUnits.second)
      val kiloJoule = Unit.withPrefix (Option.valOf (Unit.lookupPrefix "k"), SiUnits.joule)
      val mass = Quantity.make (2.0, SiUnits.kilogram)
      fun ke v =
        Quantity.scale (0.5, Quantity.mul (mass, Quantity.pow (v, 2)))

      (* 0 to 36 km/h -> 0 to 10 m/s; KE at 10 m/s = 0.5 * 2 * 100 = 100 J = 0.1 kJ *)
      val funPlot = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Speed", unit = mPerS},
        yAxis = UnitPlot.axis {label = "Kinetic Energy", unit = kiloJoule},
        title = SOME "KE(v)",
        sizePt = SOME (320.0, 200.0),
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.fun2d {
            name = SOME "KE",
            color = NONE,
            marker = Plot.MarkerNone,
            lineWidthPt = SOME 2.0
          } {
            xDomain = (Quantity.make (0.0, kmPerH), Quantity.make (36.0, kmPerH)),
            f = ke
          }
        ]
      }
      val cfFun = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d funPlot))
      val pvFun = Vector.sub (#panels2d cfFun, 0)

      (* Function with pole at 0: 1 m^2 / x over [-1 m, 1 m] *)
      val polePlot = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "x", unit = SiUnits.meter},
        yAxis = UnitPlot.axis {label = "y", unit = SiUnits.meter},
        title = NONE,
        sizePt = NONE,
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.fun2d UnitPlot.defaultSeriesStyle {
            xDomain = (Quantity.make (~1.0, SiUnits.meter), Quantity.make (1.0, SiUnits.meter)),
            f = fn q => Quantity.divOp (Quantity.make (1.0, Unit.pow (SiUnits.meter, 2)), q)
          }
        ]
      }
      val scPole = Plot.toDraw (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d polePlot))

      (* Histogram over lengths in cm converted to m, plus degenerate constant values *)
      val vals = QuantityVec.fromList ([100.0, 120.0, 180.0, 200.0, 250.0, 300.0], SiUnits.centimeter)
      val histPlot = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Length", unit = SiUnits.meter},
        yAxis = UnitPlot.axis {label = "Count", unit = Unit.dimensionless},
        title = SOME "Length Histogram",
        sizePt = SOME (320.0, 200.0),
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.histogram {
            name = SOME "Bins",
            color = SOME (Color.fromRgb8 (40, 150, 90)),
            marker = Plot.MarkerNone,
            lineWidthPt = NONE
          } {values = vals, bins = 4}
        ]
      }
      val cfHist = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d histPlot))
      val pvHist = Vector.sub (#panels2d cfHist, 0)

      (* Degenerate minVal = maxVal histogram + percent yAxis *)
      val constVals = QuantityVec.fromList ([500.0, 500.0, 500.0], SiUnits.centimeter)
      val constHist = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Length", unit = SiUnits.meter},
        yAxis = UnitPlot.axis {label = "Scaled Count", unit = SiUnits.percent},
        title = NONE,
        sizePt = NONE,
        policy = UnitConvert.defaultPolicy,
        layers = [UnitPlot.histogram UnitPlot.defaultSeriesStyle {values = constVals, bins = 3}]
      }
      val cfConst = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d constHist))
      val pvConst = Vector.sub (#panels2d cfConst, 0)

      (* Multi-panel VizFigure via toPanel *)
      val panelFig = VizFigure.row 12.0 [
        VizFigure.single (UnitPlot.toPanel funPlot),
        VizFigure.single (UnitPlot.toPanel histPlot)
      ]
      val vizComp = VizFigure.compile (FontBook.default ()) panelFig
    in
      check ("fun2d xLim covers [0, 10] m/s",
        #1 (#xLim pvFun) <= 0.001 andalso #2 (#xLim pvFun) >= 9.999);
      check ("fun2d yLim covers [0, 0.1] kJ",
        #1 (#yLim pvFun) <= 0.001 andalso #2 (#yLim pvFun) >= 0.099);
      check ("fun2d with pole at midpoint compiles and renders",
        #widthPt scPole > 0.0 andalso #heightPt scPole > 0.0);
      check ("histogram xLim covers [1.0, 3.0] m",
        #1 (#xLim pvHist) <= 1.001 andalso #2 (#xLim pvHist) >= 2.999);
      check ("histogram yLim starts at 0 and covers max bin count",
        #1 (#yLim pvHist) <= 0.001 andalso #2 (#yLim pvHist) >= 1.999);
      check ("degenerate constant histogram spans [4.5, 5.5] m",
        #1 (#xLim pvConst) <= 4.501 andalso #2 (#xLim pvConst) >= 5.499);
      check ("toPanel composes 2 panels in VizFigure",
        Vector.length (#panels vizComp) = 2 andalso #widthPt (#scene vizComp) > 640.0)
    end

  fun testPoliciesAndErrors () =
    let
      val xAxM = UnitPlot.axis {label = "x", unit = SiUnits.meter}
      val yAxJ = UnitPlot.axis {label = "E", unit = SiUnits.joule}
      val yAxKg = UnitPlot.axis {label = "m", unit = SiUnits.kilogram}
      val xsM = QuantityVec.fromList ([1.0, 2.0], SiUnits.meter)
      val ysS = QuantityVec.fromList ([1.0, 2.0], SiUnits.second)
      val ysNm = QuantityVec.fromList ([10.0, 20.0], SiUnits.newtonMeter)
      val ysEv = QuantityVec.fromList ([1.0e9, 2.0e9], SiUnits.electronVolt)

      val torqueOnEnergyIgnore = UnitPlot.unitPlot2d {
        xAxis = xAxM,
        yAxis = yAxJ,
        title = NONE,
        sizePt = NONE,
        policy = UnitConvert.ignoreKindsPolicy,
        layers = [UnitPlot.line2d UnitPlot.defaultSeriesStyle {x = xsM, y = ysNm}]
      }
      val evOnKgMassEnergy = UnitPlot.unitPlot2d {
        xAxis = xAxM,
        yAxis = yAxKg,
        title = NONE,
        sizePt = NONE,
        policy = UnitConvert.withContext (UnitRegistry.massEnergy ()),
        layers = [UnitPlot.scatter2d UnitPlot.defaultSeriesStyle {x = xsM, y = ysEv}]
      }
      val cfIgnore = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d torqueOnEnergyIgnore))
      val cfCtx = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d evOnKgMassEnergy))
    in
      check ("IgnoreKinds allows N*m on J axis",
        Vector.length (#panels2d cfIgnore) = 1);
      check ("massEnergy context allows eV on kg axis",
        Vector.length (#panels2d cfCtx) = 1);

      Expect.raises ("line2d length mismatch raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.line2d UnitPlot.defaultSeriesStyle {
          x = xsM,
          y = QuantityVec.fromList ([1.0], SiUnits.meter)
        }));
      Expect.raises ("scatter2d length mismatch raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.scatter2d UnitPlot.defaultSeriesStyle {
          x = xsM,
          y = QuantityVec.fromList ([1.0], SiUnits.meter)
        }));
      Expect.raises ("errorBars2d length mismatch raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.errorBars2d UnitPlot.defaultSeriesStyle {
          x = Vector.fromList [UncertainQuantity.exact (1.0, SiUnits.meter)],
          y = Vector.fromList [],
          k = 1.0
        }));
      Expect.raises ("errorBars2d k <= 0 raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.errorBars2d UnitPlot.defaultSeriesStyle {
          x = Vector.fromList [UncertainQuantity.exact (1.0, SiUnits.meter)],
          y = Vector.fromList [UncertainQuantity.exact (1.0, SiUnits.meter)],
          k = 0.0
        }));
      Expect.raises ("band2d length mismatch raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.band2d UnitPlot.defaultSeriesStyle {
          x = xsM, yLo = xsM, yHi = QuantityVec.fromList ([1.0], SiUnits.meter)
        }));
      Expect.raises ("histogram bins <= 0 raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.histogram UnitPlot.defaultSeriesStyle {values = xsM, bins = 0}));
      Expect.raises ("histogram empty values raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.histogram UnitPlot.defaultSeriesStyle {
          values = QuantityVec.fromList ([], SiUnits.meter),
          bins = 4
        }));

      Expect.raises ("dimension mismatch s on m yAxis raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = xAxM, title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.line2d UnitPlot.defaultSeriesStyle {x = xsM, y = ysS}]
        }));
      Expect.raises ("kind mismatch N*m on J under defaultPolicy raises KindMismatch",
        isUnitErr UnitError.KindMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = yAxJ, title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.line2d UnitPlot.defaultSeriesStyle {x = xsM, y = ysNm}]
        }));
      Expect.raises ("eV on kg without context raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = yAxKg, title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.scatter2d UnitPlot.defaultSeriesStyle {x = xsM, y = ysEv}]
        }));
      Expect.raises ("fun2d xDomain mismatch raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = xAxM, title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.fun2d UnitPlot.defaultSeriesStyle {
            xDomain = (Quantity.make (0.0, SiUnits.meter), Quantity.make (1.0, SiUnits.second)),
            f = fn q => q
          }]
        }));
      Expect.raises ("fun2d wrong return unit raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = UnitPlot.axis {label = "t", unit = SiUnits.second},
          title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.fun2d UnitPlot.defaultSeriesStyle {
            xDomain = (Quantity.make (0.0, SiUnits.meter), Quantity.make (2.0, SiUnits.meter)),
            f = fn q => q
          }]
        }));
      Expect.raises ("histogram non-dimensionless yAxis raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = xAxM, title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.histogram UnitPlot.defaultSeriesStyle {values = xsM, bins = 4}]
        }));
      Expect.raises ("histogram log yAxis raises LogScaleError",
        isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = UnitPlot.axis {label = "dB", unit = SiUnits.decibel},
          title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.histogram UnitPlot.defaultSeriesStyle {values = xsM, bins = 4}]
        }));
      Expect.raises ("non-positive sizePt raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = xAxM, title = NONE, sizePt = SOME (0.0, 200.0),
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.line2d UnitPlot.defaultSeriesStyle {x = xsM, y = xsM}]
        }));
      Expect.raises ("non-positive lineWidthPt raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.line2d {
          name = NONE, color = NONE, marker = Plot.MarkerNone, lineWidthPt = SOME 0.0
        } {x = xsM, y = xsM}));
      Expect.raises ("NaN lineWidthPt raises InvalidArgument",
        isUnitErr UnitError.InvalidArgument,
        fn () => ignore (UnitPlot.scatter2d {
          name = NONE, color = NONE, marker = Plot.MarkerCircle, lineWidthPt = SOME (0.0 / 0.0)
        } {x = xsM, y = xsM}));
      Expect.raises ("excessive histogram bins raises LimitExceeded",
        isUnitErr UnitError.LimitExceeded,
        fn () => ignore (UnitPlot.histogram UnitPlot.defaultSeriesStyle {values = xsM, bins = 100000}));
      Expect.raises ("empty QuantityVec with wrong dimension still raises DimensionMismatch",
        isUnitErr UnitError.DimensionMismatch,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = xAxM, yAxis = xAxM, title = NONE, sizePt = NONE,
          policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.line2d UnitPlot.defaultSeriesStyle {
            x = QuantityVec.fromList ([], SiUnits.meter),
            y = QuantityVec.fromList ([], SiUnits.second)
          }]
        }))
    end

  fun testAffineLogAndEdgeCases () =
    let
      (* Affine Celsius & Fahrenheit axes with errorBars2d:
         300.0 +/- 2.0 K -> 26.85 +/- 2.0 degC ([24.85, 28.85]), NOT +/- 275.15!
         300.0 +/- 2.0 K -> 80.33 +/- 3.6 degF ([76.73, 83.93]) *)
      val xT = Vector.fromList [
        UncertainQuantity.exact (1.0, SiUnits.second),
        UncertainQuantity.exact (2.0, SiUnits.second)
      ]
      val yK = Vector.fromList [
        UncertainQuantity.fromValUnc {value = 300.0, stdUnc = 2.0, unit = SiUnits.kelvin, tag = SOME "T1"},
        UncertainQuantity.fromValUnc {value = 310.0, stdUnc = 2.0, unit = SiUnits.kelvin, tag = SOME "T2"}
      ]
      val ebStyle : UnitPlot.series_style = {
        name = SOME "Temp", color = NONE, marker = Plot.MarkerCircle, lineWidthPt = SOME 1.5
      }
      val upC = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Time", unit = SiUnits.second},
        yAxis = UnitPlot.axis {label = "Temperature", unit = SiUnits.degC},
        title = SOME "Kelvin to Celsius Error Bars",
        sizePt = SOME (320.0, 200.0),
        policy = UnitConvert.defaultPolicy,
        layers = [UnitPlot.errorBars2d ebStyle {x = xT, y = yK, k = 1.0}]
      }
      val cfC = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d upC))
      val pvC = Vector.sub (#panels2d cfC, 0)
      val (yLoC, yHiC) = #yLim pvC
      val hasHitC = Vector.exists (fn (_, h) =>
        case h of Plot.HitPoint2d {series = "Temp", x, y, ...} =>
          approx (x, 1.0, 1.0e~6) andalso approx (y, 26.85, 1.0e~6)
        | _ => false) (#hits cfC)

      val upF = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Time", unit = SiUnits.second},
        yAxis = UnitPlot.axis {label = "Temperature", unit = SiUnits.degF},
        title = SOME "Kelvin to Fahrenheit Error Bars",
        sizePt = SOME (320.0, 200.0),
        policy = UnitConvert.defaultPolicy,
        layers = [UnitPlot.errorBars2d ebStyle {x = xT, y = yK, k = 1.0}]
      }
      val cfF = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d upF))
      val pvF = Vector.sub (#panels2d cfF, 0)
      val (yLoF, yHiF) = #yLim pvF
      val hasHitF = Vector.exists (fn (_, h) =>
        case h of Plot.HitPoint2d {series = "Temp", x, y, ...} =>
          approx (x, 1.0, 1.0e~6) andalso approx (y, 80.33, 1.0e~4)
        | _ => false) (#hits cfF)

      (* Logarithmic dBm display axis with errorBars2d:
         10.0 +/- 1.0 mW -> 10.0 dBm with asymmetric [9.5424, 10.4139] dBm *)
      val mW = Unit.withPrefix (Option.valOf (Unit.lookupPrefix "m"), SiUnits.watt)
      val yPow = Vector.fromList [
        UncertainQuantity.fromValUnc {value = 10.0, stdUnc = 1.0, unit = mW, tag = SOME "P1"},
        UncertainQuantity.fromValUnc {value = 100.0, stdUnc = 10.0, unit = mW, tag = SOME "P2"}
      ]
      val upDbm = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "", unit = SiUnits.second},
        yAxis = UnitPlot.axis {label = "Power", unit = SiUnits.dBm},
        title = SOME "Power in dBm",
        sizePt = SOME (320.0, 200.0),
        policy = UnitConvert.defaultPolicy,
        layers = [UnitPlot.errorBars2d {
          name = SOME "RF", color = NONE, marker = Plot.MarkerSquare, lineWidthPt = NONE
        } {x = xT, y = yPow, k = 1.0}]
      }
      val cfDbm = Plot.compile (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d upDbm))
      val pvDbm = Vector.sub (#panels2d cfDbm, 0)
      val (yLoDbm, yHiDbm) = #yLim pvDbm
      val hasHitDbm = Vector.exists (fn (_, h) =>
        case h of Plot.HitPoint2d {series = "RF", x, y, ...} =>
          approx (x, 1.0, 1.0e~6) andalso approx (y, 10.0, 1.0e~6)
        | _ => false) (#hits cfDbm)

      (* Large-magnitude constant histogram (1e16 +/- 0.5 used to collapse lo = hi and raise Domain) *)
      val hugeConst = QuantityVec.fromList ([1.0e16, 1.0e16, 1.0e16], SiUnits.meter)
      val upHugeHist = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "x", unit = SiUnits.meter},
        yAxis = UnitPlot.axis {label = "Count", unit = Unit.dimensionless},
        title = NONE, sizePt = NONE, policy = UnitConvert.defaultPolicy,
        layers = [UnitPlot.histogram UnitPlot.defaultSeriesStyle {values = hugeConst, bins = 4}]
      }
      val scHugeHist = Plot.toDraw (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d upHugeHist))

      (* Empty series and single-bin histogram and reversed fun2d domain *)
      val emptyPlot = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "x", unit = SiUnits.meter},
        yAxis = UnitPlot.axis {label = "y", unit = SiUnits.meter},
        title = NONE, sizePt = NONE, policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.line2d UnitPlot.defaultSeriesStyle {
            x = QuantityVec.fromList ([], SiUnits.meter),
            y = QuantityVec.fromList ([], SiUnits.meter)
          },
          UnitPlot.errorBars2d UnitPlot.defaultSeriesStyle {
            x = Vector.fromList [], y = Vector.fromList [], k = 1.0
          },
          UnitPlot.fun2d UnitPlot.defaultSeriesStyle {
            xDomain = (Quantity.make (2.0, SiUnits.meter), Quantity.make (0.0, SiUnits.meter)),
            f = fn q => q
          }
        ]
      }
      val scEmpty = Plot.toDraw (FontBook.default ()) (Plot.single (UnitPlot.toPlot2d emptyPlot))
    in
      check ("degC center hit at 26.85 C", hasHitC);
      check ("degC yLim tightly encloses [24.85, 38.85] without 273.15 offset corruption",
        yLoC > 20.0 andalso yLoC <= 24.86 andalso yHiC >= 38.84 andalso yHiC < 45.0);
      check ("degF center hit at 80.33 F", hasHitF);
      check ("degF yLim tightly encloses [76.73, 101.93] using delta scaling (1.8x)",
        yLoF > 70.0 andalso yLoF <= 76.74 andalso yHiF >= 101.92 andalso yHiF < 110.0);
      check ("dBm center hit at 10.0 dBm", hasHitDbm);
      check ("dBm yLim encloses asymmetric [9.54, 20.41] dBm",
        yLoDbm <= 9.55 andalso yHiDbm >= 20.41);
      check ("huge constant histogram renders cleanly without Domain",
        #widthPt scHugeHist > 0.0 andalso #heightPt scHugeHist > 0.0);
      check ("empty series and reversed fun2d domain render cleanly",
        #widthPt scEmpty > 0.0 andalso #heightPt scEmpty > 0.0);
      Expect.raises ("dBm errorBar crossing <= 0 linear power raises LogScaleError",
        isUnitErr UnitError.LogScaleError,
        fn () => ignore (UnitPlot.unitPlot2d {
          xAxis = UnitPlot.axis {label = "t", unit = SiUnits.second},
          yAxis = UnitPlot.axis {label = "P", unit = SiUnits.dBm},
          title = NONE, sizePt = NONE, policy = UnitConvert.defaultPolicy,
          layers = [UnitPlot.errorBars2d UnitPlot.defaultSeriesStyle {
            x = Vector.fromList [UncertainQuantity.exact (1.0, SiUnits.second)],
            y = Vector.fromList [UncertainQuantity.fromValUnc {value = 1.0, stdUnc = 2.0, unit = mW, tag = NONE}],
            k = 1.0
          }]
        }))
    end

  val suite = Test.describe "units/plot" [
    Test.it "axis formatting, line2d, and scatter2d" testAxisFormattingAndLineScatter,
    Test.it "errorBars2d and band2d" testErrorBarsAndBands,
    Test.it "fun2d, histogram, and toPanel" testFun2dAndHistogram,
    Test.it "policies and error cases" testPoliciesAndErrors,
    Test.it "affine, logarithmic, and edge cases" testAffineLogAndEdgeCases
  ]
end

structure UnitsPlotTestsMain =
  Main (struct val name = "units/plot" val tests = UnitsPlotTests.suite end)
val () = UnitsPlotTestsMain.main ()
