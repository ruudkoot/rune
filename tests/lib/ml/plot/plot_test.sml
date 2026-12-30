(* libraries: test/unit collections color geom2d font image draw viz plot svg svg/draw png tensor math/float stats/core ml ml/plot *)
(* Unit tests for MlPlotTheme and all 16 MlPlot diagnostic visualizations. *)
structure MlPlotTests =
struct
  val check = Expect.that

  fun isMlErr (expectedCode : MlError.error_code) (ex : exn) : bool =
    case ex of
      MlError.MlError {code, ...} => code = expectedCode
    | _ => false

  fun isAnyMlErr (ex : exn) : bool =
    case ex of
      MlError.MlError _ => true
    | _ => false

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle MlError.MlError e => Expect.fail (MlError.format e)

  fun verifyFigure (book : FontBook.t, name : string, fig : Plot.figure) : bool =
    let
      val sc = Plot.toDraw book fig
      val svgDoc = SvgDraw.fromDraw sc
      val svgStr = Svg.toString svgDoc
      val hasSvg = String.isSubstring "<svg" svgStr andalso String.size svgStr > 100
      val img = Plot.toImage (book, {dpi = 48.0, supersample = 1}) fig
      val pngBytes = Png.encode img
      val pngOk =
        Image.width img > 20 andalso Image.height img > 20
        andalso Word8Vector.length pngBytes > 32
        andalso Word8Vector.sub (pngBytes, 0) = 0wx89
        andalso Word8Vector.sub (pngBytes, 1) = 0wx50
    in
      if not (#widthPt sc > 0.0 andalso #heightPt sc > 0.0 andalso hasSvg andalso pngOk) then
        (Expect.fail (name ^ ": invalid scene/SVG/PNG output"); false)
      else true
    end

  fun testThemes () =
    let
      val pub = MlPlotTheme.publication
      val drk = MlPlotTheme.dark
      val shp = MlPlotTheme.shapTheme
      val pubResized = MlPlotTheme.withSizePt (360.0, 240.0) pub
      val pubClassic = MlPlotTheme.withPlotTheme PlotTheme.classic pub
    in
      check ("publication theme valid",
        Vector.length (#palette pub) >= 6
        andalso List.length (#confusionCmap pub) >= 2
        andalso List.length (#shapDivergingCmap pub) >= 2
        andalso Real.== (#widthPt (#plotTheme pubResized), 360.0)
        andalso Real.== (#heightPt (#plotTheme pubResized), 240.0)
        andalso #showTopRightSpines (#plotTheme pubClassic));
      check ("dark theme has dark background",
        Color.luminance (#background (#base (#plotTheme drk))) < 0.1);
      check ("shapTheme has distinct pos/neg colors",
        not (Color.approxEqual 0.01 (#shapPosColor shp, #shapNegColor shp)))
    end

  fun testAll16Plots () =
    let
      val book = FontBook.default ()
      val opts = MlPlot.defaultOpts
      val darkOpts : MlPlot.plot_opts = {
        title = SOME "Dark Theme Test",
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 320.0,
        heightPt = 220.0,
        theme = MlPlotTheme.dark
      }
      val shapOpts : MlPlot.plot_opts = {
        title = NONE,
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 360.0,
        heightPt = 240.0,
        theme = MlPlotTheme.shapTheme
      }

      (* Binary classification data *)
      val yTrueBin = Tensor.fromList TensorDtype.i64 ([10], List.map Int64.fromInt [0, 0, 0, 0, 0, 1, 1, 1, 1, 1])
      val yScoreBin = Tensor.fromList TensorDtype.f64 ([10], [0.05, 0.12, 0.35, 0.18, 0.42, 0.55, 0.72, 0.88, 0.64, 0.95])
      val yPredMulti = Tensor.fromList TensorDtype.i64 ([10], List.map Int64.fromInt [0, 0, 1, 0, 2, 1, 1, 2, 2, 2])
      val yTrueMulti = Tensor.fromList TensorDtype.i64 ([10], List.map Int64.fromInt [0, 0, 0, 1, 1, 1, 1, 2, 2, 2])

      (* 1. rocCurvePlot *)
      val figRoc = MlPlot.rocCurvePlot opts {yTrue = yTrueBin, yScore = yScoreBin, label = SOME "LogReg"}
      (* 2. prCurvePlot *)
      val figPr = MlPlot.prCurvePlot darkOpts {yTrue = yTrueBin, yScore = yScoreBin, label = SOME "LogReg"}
      (* 3. confusionMatrixPlot *)
      val figCm = MlPlot.confusionMatrixPlot opts {
        yTrue = yTrueMulti,
        yPred = yPredMulti,
        labels = NONE,
        classNames = SOME (Vector.fromList ["Setosa", "Versicolor", "Virginica"]),
        normalize = true
      }
      (* 4. calibrationPlot *)
      val figCal = MlPlot.calibrationPlot opts {
        yTrue = yTrueBin,
        yProb = yScoreBin,
        nBins = 4,
        strategy = "uniform",
        label = SOME "RF"
      }

      (* 5. learningCurvePlot *)
      val trainSizes = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [20, 40, 60, 80])
      val trScores = Tensor.fromList TensorDtype.f64 ([4, 3], [
        0.95, 0.93, 0.94,
        0.91, 0.90, 0.92,
        0.89, 0.88, 0.90,
        0.87, 0.88, 0.86
      ])
      val teScores = Tensor.fromList TensorDtype.f64 ([4, 3], [
        0.70, 0.72, 0.68,
        0.78, 0.76, 0.79,
        0.82, 0.81, 0.84,
        0.84, 0.85, 0.83
      ])
      val figLc = MlPlot.learningCurvePlot opts {
        trainSizes = trainSizes,
        trainScores = trScores,
        testScores = teScores
      }

      (* 6. validationCurvePlot *)
      val pVals = Tensor.fromList TensorDtype.f64 ([4], [0.01, 0.1, 1.0, 10.0])
      val figVc = MlPlot.validationCurvePlot opts {
        paramValues = pVals,
        trainScores = trScores,
        testScores = teScores,
        logX = true
      }

      (* 7. decisionBoundaryPlot *)
      val {x = moonsX, y = moonsY} = MlDataset.makeMoons {nSamples = 40, noise = 0.15, shuffle = true, seed = 0w42}
      val lrModel = MlLinear.fitLogistic MlLinear.defaultLogisticConfig (MlMatrix.Dense moonsX, moonsY)
      val figDb = MlPlot.decisionBoundaryPlot opts {
        x = moonsX,
        y = moonsY,
        predictFn = fn gx => MlLinear.predictProbaLogistic lrModel (MlMatrix.Dense gx),
        resolution = 20,
        padding = 0.15
      }

      (* 8. dendrogramPlot *)
      val {x = blobsX, y = blobsY, ...} = MlDataset.makeBlobs {
        nSamples = 18, nFeatures = 3, centers = 3, clusterStd = 0.5, seed = 0w7
      }
      val agg = MlCluster.fitAgglomerative MlCluster.defaultAgglomerativeConfig blobsX
      val linkage = MlCluster.agglomerativeLinkage agg
      val figDend = MlPlot.dendrogramPlot opts {
        linkage = linkage,
        labels = NONE,
        colorThreshold = NONE,
        leafRotationDeg = 45.0
      }

      (* 9. screePlot & 10. biplot *)
      val iris = MlDataset.loadIris ()
      val pcaM = MlDimReduce.fitPca {
        nComponents = SOME 4,
        svdSolver = MlDimReduce.FullSvd,
        whiten = false,
        iteratedPower = 2,
        seed = 0w1
      } (#x iris)
      val pInfo = MlDimReduce.pcaInfo pcaM
      val scores = MlDimReduce.transformPca pcaM (#x iris)
      val figScree = MlPlot.screePlot opts {
        explainedVarianceRatio = #explainedVarianceRatio pInfo,
        showCumulative = true
      }
      val figBiplot = MlPlot.biplot opts {
        scores = scores,
        loadings = #components pInfo,
        featureNames = SOME (#featureNames iris),
        labels = SOME (#y iris),
        pcIndices = (0, 1),
        scaleArrows = 1.0
      }

      (* 11. embeddingPlot (discrete and continuous) *)
      val figEmbDisc = MlPlot.embeddingPlot opts {
        embedding = scores,
        colorBy = MlPlot.ColorDiscrete {labels = #y iris, classNames = SOME (#targetNames iris)},
        dims = (0, 1)
      }
      val contVals = Tensor.slice (blobsX, [Tensor.All, Tensor.Idx 0])
      val figEmbCont = MlPlot.embeddingPlot opts {
        embedding = blobsX,
        colorBy = MlPlot.ColorContinuous {values = contVals, label = SOME "Feature 0", cmap = NONE},
        dims = (0, 1)
      }

      (* 12. featureImportancePlot *)
      val imps = Tensor.fromList TensorDtype.f64 ([5], [0.42, 0.08, 0.27, 0.15, 0.08])
      val impStd = Tensor.fromList TensorDtype.f64 ([5], [0.05, 0.02, 0.04, 0.03, 0.01])
      val fNames5 = Vector.fromList ["Age", "Income", "Tenure", "Balance", "Score"]
      val figImp = MlPlot.featureImportancePlot opts {
        importances = imps,
        std = SOME impStd,
        featureNames = SOME fNames5,
        maxDisplay = SOME 4
      }

      (* 13. pdpPlot1d & 14. pdpPlot2d *)
      val {x = regX, y = regY, ...} = MlDataset.makeRegression {
        nSamples = 36, nFeatures = 4, nInformative = 3, nTargets = 1, bias = 0.5, noise = 0.1, seed = 0w19
      }
      val ridgeM = MlLinear.fitRidge {alpha = 1.0, fitIntercept = true, tol = 1.0e~6, maxIter = 500}
                     (MlMatrix.Dense regX, regY)
      val predReg = fn xx => MlLinear.predictRidge ridgeM (MlMatrix.Dense xx)
      val pdp1 = MlExplain.partialDependence1d {
        predictFn = predReg,
        x = regX,
        feature = 0,
        gridResolution = 12,
        percentiles = (0.05, 0.95)
      }
      val pdp2 = MlExplain.partialDependence2d {
        predictFn = predReg,
        x = regX,
        features = (0, 1),
        gridResolution = (8, 8),
        percentiles = (0.05, 0.95)
      }
      val figPdp1 = MlPlot.pdpPlot1d opts {
        grid = #grid pdp1,
        average = #average pdp1,
        individual = SOME (#individual pdp1),
        targetIndex = NONE,
        maxIceLines = 15
      }
      val figPdp2 = MlPlot.pdpPlot2d opts {
        gridX = #gridX pdp2,
        gridY = #gridY pdp2,
        average = #average pdp2,
        targetIndex = NONE,
        levels = 8
      }

      (* 15. shapWaterfallPlot & 16. shapSummaryPlot (ShapBar + ShapBeeswarm) *)
      val gbdtReg = MlGbdt.fitRegressor {
        config = {
          nEstimators = 8,
          learningRate = 0.2,
          maxDepth = 3,
          growth = MlGbdt.DepthWise,
          splitMethod = MlGbdt.Exact,
          minChildWeight = 1.0,
          minSamplesLeaf = 1,
          regLambda = 1.0,
          regAlpha = 0.0,
          minSplitGain = 0.0,
          subsample = 1.0,
          colsampleByTree = 1.0,
          colsampleByLevel = 1.0,
          categoricalFeatures = [],
          monotonicConstraints = NONE,
          interactionConstraints = NONE,
          earlyStoppingRounds = NONE,
          valFraction = 0.1,
          seed = 0w11
        },
        loss = MlGbdt.SquaredError
      } (regX, regY)
      val shapExp = MlExplain.treeShapGbdtRegressor MlExplain.TreePathDependent gbdtReg regX
      val base0 = Tensor.item (#baseValues shapExp)
      val phi0 = Tensor.slice (#values shapExp, [Tensor.Idx 0, Tensor.All])
      val feat0 = Tensor.slice (regX, [Tensor.Idx 0, Tensor.All])
      val fNames4 = Vector.fromList ["x0", "x1", "x2", "x3"]
      val figWf = MlPlot.shapWaterfallPlot shapOpts {
        baseValue = base0,
        shapValues = phi0,
        featureValues = SOME feat0,
        featureNames = SOME fNames4,
        maxDisplay = 3
      }
      val figShapBar = MlPlot.shapSummaryPlot shapOpts {
        shapValues = #values shapExp,
        features = SOME regX,
        featureNames = SOME fNames4,
        maxDisplay = 4,
        kind = MlPlot.ShapBar
      }
      val figShapBee = MlPlot.shapSummaryPlot shapOpts {
        shapValues = #values shapExp,
        features = SOME regX,
        featureNames = SOME fNames4,
        maxDisplay = 4,
        kind = MlPlot.ShapBeeswarm
      }
      val _ = blobsY
    in
      check ("1. rocCurvePlot SVG+PNG", verifyFigure (book, "rocCurvePlot", figRoc));
      check ("2. prCurvePlot SVG+PNG", verifyFigure (book, "prCurvePlot", figPr));
      check ("3. confusionMatrixPlot SVG+PNG", verifyFigure (book, "confusionMatrixPlot", figCm));
      check ("4. calibrationPlot SVG+PNG", verifyFigure (book, "calibrationPlot", figCal));
      check ("5. learningCurvePlot SVG+PNG", verifyFigure (book, "learningCurvePlot", figLc));
      check ("6. validationCurvePlot SVG+PNG", verifyFigure (book, "validationCurvePlot", figVc));
      check ("7. decisionBoundaryPlot SVG+PNG", verifyFigure (book, "decisionBoundaryPlot", figDb));
      check ("8. dendrogramPlot SVG+PNG", verifyFigure (book, "dendrogramPlot", figDend));
      check ("9. screePlot SVG+PNG", verifyFigure (book, "screePlot", figScree));
      check ("10. biplot SVG+PNG", verifyFigure (book, "biplot", figBiplot));
      check ("11a. embeddingPlot discrete SVG+PNG", verifyFigure (book, "embeddingPlot-discrete", figEmbDisc));
      check ("11b. embeddingPlot continuous SVG+PNG", verifyFigure (book, "embeddingPlot-continuous", figEmbCont));
      check ("12. featureImportancePlot SVG+PNG", verifyFigure (book, "featureImportancePlot", figImp));
      check ("13. pdpPlot1d SVG+PNG", verifyFigure (book, "pdpPlot1d", figPdp1));
      check ("14. pdpPlot2d SVG+PNG", verifyFigure (book, "pdpPlot2d", figPdp2));
      check ("15. shapWaterfallPlot SVG+PNG", verifyFigure (book, "shapWaterfallPlot", figWf));
      check ("16a. shapSummaryPlot ShapBar SVG+PNG", verifyFigure (book, "shapSummaryPlot-bar", figShapBar));
      check ("16b. shapSummaryPlot ShapBeeswarm SVG+PNG", verifyFigure (book, "shapSummaryPlot-beeswarm", figShapBee))
    end

  fun testValidationErrors () =
    let
      val opts = MlPlot.defaultOpts
      val badOpts : MlPlot.plot_opts = {
        title = NONE, xLabel = NONE, yLabel = NONE,
        widthPt = ~10.0, heightPt = 100.0, theme = MlPlotTheme.publication
      }
      val yBin = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 1, 1])
      val yScore = Tensor.fromList TensorDtype.f64 ([4], [0.1, 0.2, 0.8, 0.9])
      val v3 = Tensor.fromList TensorDtype.f64 ([3], [0.2, 0.3, 0.5])
      val x3 = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 2.0, 3.0,
        4.0, 5.0, 6.0,
        7.0, 8.0, 9.0
      ])
      val nan = 0.0 / 0.0
    in
      Expect.raises ("negative widthPt rejected", isMlErr MlError.InvalidConfig,
        fn () => MlPlot.rocCurvePlot badOpts {yTrue = yBin, yScore = yScore, label = NONE});
      Expect.raises ("confusionMatrixPlot classNames mismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlPlot.confusionMatrixPlot opts {
          yTrue = yBin, yPred = yBin, labels = NONE,
          classNames = SOME (Vector.fromList ["onlyOne"]), normalize = false
        });
      Expect.raises ("learningCurvePlot row mismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlPlot.learningCurvePlot opts {
          trainSizes = Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [10, 20]),
          trainScores = Tensor.fromList TensorDtype.f64 ([3, 2], [0.5, 0.5, 0.6, 0.6, 0.7, 0.7]),
          testScores = Tensor.fromList TensorDtype.f64 ([2, 2], [0.5, 0.5, 0.6, 0.6])
        });
      Expect.raises ("validationCurvePlot non-positive logX", isMlErr MlError.InvalidInput,
        fn () => MlPlot.validationCurvePlot opts {
          paramValues = Tensor.fromList TensorDtype.f64 ([2], [0.0, 1.0]),
          trainScores = Tensor.fromList TensorDtype.f64 ([2, 2], [0.5, 0.5, 0.6, 0.6]),
          testScores = Tensor.fromList TensorDtype.f64 ([2, 2], [0.5, 0.5, 0.6, 0.6]),
          logX = true
        });
      Expect.raises ("decisionBoundaryPlot requires 2-D features", isMlErr MlError.ShapeMismatch,
        fn () => MlPlot.decisionBoundaryPlot opts {
          x = x3,
          y = Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 0]),
          predictFn = fn _ => v3,
          resolution = 10,
          padding = 0.1
        });
      Expect.raises ("dendrogramPlot bad linkage cols", isMlErr MlError.ShapeMismatch,
        fn () => MlPlot.dendrogramPlot opts {
          linkage = x3,
          labels = NONE,
          colorThreshold = NONE,
          leafRotationDeg = 0.0
        });
      Expect.raises ("dendrogramPlot cyclic linkage", isMlErr MlError.InvalidInput,
        fn () => MlPlot.dendrogramPlot opts {
          linkage = Tensor.fromList TensorDtype.f64 ([2, 4], [
            0.0, 0.0, 1.0, 2.0,
            1.0, 2.0, 2.0, 3.0
          ]),
          labels = NONE,
          colorThreshold = NONE,
          leafRotationDeg = 0.0
        });
      Expect.raises ("screePlot negative variance", isMlErr MlError.InvalidInput,
        fn () => MlPlot.screePlot opts {
          explainedVarianceRatio = Tensor.fromList TensorDtype.f64 ([2], [0.8, ~0.1]),
          showCumulative = true
        });
      Expect.raises ("biplot non-finite scores", isMlErr MlError.NonFiniteInput,
        fn () => MlPlot.biplot opts {
          scores = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, nan, 2.0, 3.0]),
          loadings = Tensor.fromList TensorDtype.f64 ([2, 2], [1.0, 0.0, 0.0, 1.0]),
          featureNames = NONE,
          labels = NONE,
          pcIndices = (0, 1),
          scaleArrows = 1.0
        });
      Expect.raises ("embeddingPlot invalid dims", isMlErr MlError.InvalidInput,
        fn () => MlPlot.embeddingPlot opts {
          embedding = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 1.0, 2.0, 3.0]),
          colorBy = MlPlot.ColorNone,
          dims = (0, 0)
        });
      Expect.raises ("featureImportancePlot negative std", isMlErr MlError.InvalidInput,
        fn () => MlPlot.featureImportancePlot opts {
          importances = v3,
          std = SOME (Tensor.fromList TensorDtype.f64 ([3], [0.1, ~0.1, 0.1])),
          featureNames = NONE,
          maxDisplay = NONE
        });
      Expect.raises ("pdpPlot1d out-of-range targetIndex", isAnyMlErr,
        fn () => MlPlot.pdpPlot1d opts {
          grid = v3,
          average = v3,
          individual = NONE,
          targetIndex = SOME 1,
          maxIceLines = 5
        });
      Expect.raises ("pdpPlot2d shape mismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlPlot.pdpPlot2d opts {
          gridX = Tensor.fromList TensorDtype.f64 ([2], [0.0, 1.0]),
          gridY = Tensor.fromList TensorDtype.f64 ([2], [0.0, 1.0]),
          average = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]),
          targetIndex = NONE,
          levels = 4
        });
      Expect.raises ("shapWaterfallPlot maxDisplay = 0", isMlErr MlError.InvalidConfig,
        fn () => MlPlot.shapWaterfallPlot opts {
          baseValue = 0.0,
          shapValues = v3,
          featureValues = NONE,
          featureNames = NONE,
          maxDisplay = 0
        });
      Expect.raises ("shapSummaryPlot feature shape mismatch", isMlErr MlError.ShapeMismatch,
        fn () => MlPlot.shapSummaryPlot opts {
          shapValues = x3,
          features = SOME (Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])),
          featureNames = NONE,
          maxDisplay = 3,
          kind = MlPlot.ShapBeeswarm
        });
      Expect.raises ("rocCurvePlot single-class all-zeros rejected", isMlErr MlError.InvalidLabel,
        fn () => MlPlot.rocCurvePlot opts {
          yTrue = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 0, 0]),
          yScore = yScore,
          label = NONE
        });
      Expect.raises ("prCurvePlot single-class all-ones rejected", isMlErr MlError.InvalidLabel,
        fn () => MlPlot.prCurvePlot opts {
          yTrue = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [1, 1, 1, 1]),
          yScore = yScore,
          label = NONE
        });
      Expect.raises ("decisionBoundaryPlot resolution > 512 rejected", isMlErr MlError.InvalidConfig,
        fn () => MlPlot.decisionBoundaryPlot opts {
          x = Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 0.0, 1.0, 1.0]),
          y = Tensor.fromList TensorDtype.i64 ([2], List.map Int64.fromInt [0, 1]),
          predictFn = fn gx => Tensor.zeros TensorDtype.f64 [List.hd (Tensor.shape gx)],
          resolution = 1000,
          padding = 0.1
        });
      Expect.raises ("dendrogramPlot fractional node index rejected", isMlErr MlError.InvalidInput,
        fn () => MlPlot.dendrogramPlot opts {
          linkage = Tensor.fromList TensorDtype.f64 ([1, 4], [0.4, 1.0, 1.0, 2.0]),
          labels = NONE,
          colorThreshold = NONE,
          leafRotationDeg = 0.0
        });
      Expect.raises ("dendrogramPlot overflowing node index rejected cleanly", isMlErr MlError.InvalidInput,
        fn () => MlPlot.dendrogramPlot opts {
          linkage = Tensor.fromList TensorDtype.f64 ([1, 4], [1.0e20, 1.0, 1.0, 2.0]),
          labels = NONE,
          colorThreshold = NONE,
          leafRotationDeg = 0.0
        });
      Expect.raises ("pdpPlot2d non-monotonic interior gridX rejected", isMlErr MlError.InvalidInput,
        fn () => MlPlot.pdpPlot2d opts {
          gridX = Tensor.fromList TensorDtype.f64 ([4], [0.0, 2.0, 1.0, 3.0]),
          gridY = Tensor.fromList TensorDtype.f64 ([2], [0.0, 1.0]),
          average = Tensor.zeros TensorDtype.f64 [4, 2],
          targetIndex = NONE,
          levels = 4
        });
      Expect.raises ("shapWaterfallPlot cumulative overflow rejected", isMlErr MlError.NonFiniteInput,
        fn () => MlPlot.shapWaterfallPlot opts {
          baseValue = 1.0e308,
          shapValues = Tensor.fromList TensorDtype.f64 ([2], [1.0e308, 1.0]),
          featureValues = NONE,
          featureNames = NONE,
          maxDisplay = 2
        })
    end

  fun testEdgeCasesAndHardening () =
    let
      val book = FontBook.default ()
      val opts = MlPlot.defaultOpts
      val nan = 0.0 / 0.0

      (* 1. Non-{0,1} binary labels {-1, 0} in PR curve: positive label is 0 -> baseline = 0.50 *)
      val yNegZero = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [~1, ~1, 0, 0])
      val sc4 = Tensor.fromList TensorDtype.f64 ([4], [0.1, 0.3, 0.7, 0.9])
      val figPrCustom = MlPlot.prCurvePlot opts {yTrue = yNegZero, yScore = sc4, label = SOME "M"}
      val cfPr = Plot.compile book figPrCustom
      val hasBase050 = Vector.exists (fn (_, h) =>
        case h of Plot.HitLegendItem {series, ...} => String.isSubstring "0.50" series | _ => false) (#hits cfPr)

      (* 2. Normalized confusion matrix with an all-zero row (absent class 2) *)
      val figCmZeroRow = MlPlot.confusionMatrixPlot opts {
        yTrue = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 0, 1, 1]),
        yPred = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 1, 1]),
        labels = SOME (Tensor.fromList TensorDtype.i64 ([3], List.map Int64.fromInt [0, 1, 2])),
        classNames = SOME (Vector.fromList ["A", "B", "Absent"]),
        normalize = true
      }

      (* 3. Decision boundary with constant feature + padding=0.0, tiny scale, and multiclass kOut=3 *)
      val constX = Tensor.fromList TensorDtype.f64 ([4, 2], [5.0, 1.0, 5.0, 2.0, 5.0, 3.0, 5.0, 4.0])
      val y3 = Tensor.fromList TensorDtype.i64 ([4], List.map Int64.fromInt [0, 1, 2, 0])
      val figDbConst = MlPlot.decisionBoundaryPlot opts {
        x = constX,
        y = y3,
        predictFn = fn gx =>
          let
            val m = List.hd (Tensor.shape gx)
            val rv = Tensor.toRealVector (Tensor.contiguous gx)
          in
            Tensor.fromRealVector ([m, 3], RealVector.tabulate (m * 3, fn idx =>
              let val row = idx div 3 val c = idx mod 3 val yv = RealVector.sub (rv, row * 2 + 1)
              in if c = 0 then yv else if c = 1 then 2.5 else 5.0 - yv end))
          end,
        resolution = 10,
        padding = 0.0
      }

      (* 4. Deep caterpillar dendrogram (500 merges, iterative stack-safe!) + 180-deg rotation *)
      val nDeep = 500
      val deepLink = Tensor.fromRealVector ([nDeep - 1, 4], RealVector.tabulate ((nDeep - 1) * 4, fn idx =>
        let
          val r = idx div 4
          val c = idx mod 4
        in
          if c = 0 then Real.fromInt (if r = 0 then 0 else nDeep + r - 1)
          else if c = 1 then Real.fromInt (r + 1)
          else if c = 2 then Real.fromInt (r + 1) * 0.1
          else Real.fromInt (r + 2)
        end))
      val figDendDeep = MlPlot.dendrogramPlot opts {
        linkage = deepLink,
        labels = NONE,
        colorThreshold = NONE,
        leafRotationDeg = 180.0
      }

      (* 5. Feature importance with all zeros and tiny 1e-9 importances *)
      val figImpZero = MlPlot.featureImportancePlot opts {
        importances = Tensor.zeros TensorDtype.f64 [3],
        std = NONE, featureNames = NONE, maxDisplay = NONE
      }
      val figImpTiny = MlPlot.featureImportancePlot opts {
        importances = Tensor.fromList TensorDtype.f64 ([3], [1.0e~9, 3.0e~9, 2.0e~9]),
        std = NONE, featureNames = NONE, maxDisplay = NONE
      }

      (* 6. SHAP beeswarm with constant features & all-zero SHAP values + MlPlotTheme.withSizePt NaN guard *)
      val figShapConst = MlPlot.shapSummaryPlot opts {
        shapValues = Tensor.zeros TensorDtype.f64 [6, 3],
        features = SOME (Tensor.full TensorDtype.f64 ([6, 3], 42.0)),
        featureNames = NONE, maxDisplay = 3, kind = MlPlot.ShapBeeswarm
      }
      val safeTheme = MlPlotTheme.withSizePt (nan, ~20.0) MlPlotTheme.publication
    in
      check ("prCurvePlot non-{0,1} labels baseline = 0.50", hasBase050);
      check ("confusionMatrixPlot normalized zero row", verifyFigure (book, "cm-zero-row", figCmZeroRow));
      check ("decisionBoundaryPlot constant feature & multiclass", verifyFigure (book, "db-const", figDbConst));
      check ("dendrogramPlot deep 500-chain + 180deg", verifyFigure (book, "dend-deep", figDendDeep));
      check ("featureImportancePlot all zeros", verifyFigure (book, "imp-zero", figImpZero));
      check ("featureImportancePlot tiny scale", verifyFigure (book, "imp-tiny", figImpTiny));
      check ("shapSummaryPlot constant features & zero SHAP", verifyFigure (book, "shap-const", figShapConst));
      check ("MlPlotTheme.withSizePt sanitizes NaN/negative",
        Real.isFinite (#widthPt (#plotTheme safeTheme)) andalso #widthPt (#plotTheme safeTheme) >= 40.0
        andalso #heightPt (#plotTheme safeTheme) >= 40.0)
    end

  val tests =
    Test.describe "ml/plot"
      [Test.it "themes" (fn () => wrapDiag testThemes),
       Test.it "all-16-plots" (fn () => wrapDiag testAll16Plots),
       Test.it "validation-errors" (fn () => wrapDiag testValidationErrors),
       Test.it "edge-cases-and-hardening" (fn () => wrapDiag testEdgeCasesAndHardening)]
end

structure MlPlotTestsMain =
  Main (struct val name = "ml/plot" val tests = MlPlotTests.tests end)
val () = MlPlotTestsMain.main ()
