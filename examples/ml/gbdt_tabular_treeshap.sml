(* Standalone Rune-only example: Mixed-type Rel.t tabular pipeline with
   MlRel.fitRelTransformer, HistGbdtClassifier (NaN + categorical + monotonic
   constraints), exact TreeSHAP verification, XGBoost JSON round-trip, and
   diagnostic Waterfall + ROC SVG export. Supports --out DIR and -h/--help. *)
structure GbdtTabularTreeshapExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("gbdt_tabular_treeshap failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun makeCreditRel (nRows : int, seed : Word64.word) : Rel.t =
    let
      fun gen (i, g, incAcc, debtAcc, tenAcc, segAcc, lblAcc) =
        if i >= nRows then
          Rel.fromColumns [
            RelCol.fromOptList (RelCol.real "income") (List.rev incAcc),
            RelCol.fromList (RelCol.real "debt_ratio") (List.rev debtAcc),
            RelCol.fromList (RelCol.int "tenure") (List.rev tenAcc),
            RelCol.fromList (RelCol.string "segment") (List.rev segAcc),
            RelCol.fromList (RelCol.int64 "default_risk") (List.rev lblAcc)
          ]
        else
          let
            val (u1, g1) = Random.real g
            val (u2, g2) = Random.real g1
            val (u3, g3) = Random.real g2
            val (u4, g4) = Random.real g3
            val incVal = 30.0 + 90.0 * u1
            val incOpt = if i mod 11 = 0 then NONE else SOME incVal
            val debt = 0.05 + 0.85 * u2
            val tenure = 1 + Real.floor (15.0 * u3)
            val segIdx = Real.floor (3.0 * u4) mod 3
            val segStr =
              case segIdx of
                0 => "retail"
              | 1 => "smb"
              | _ => "corp"
            val segPenalty = if segIdx = 0 then 0.55 else if segIdx = 1 then 0.25 else ~0.45
            val logit = 4.2 * (debt - 0.45) - 0.015 * (incVal - 65.0) - 0.08 * Real.fromInt tenure + segPenalty
            val lbl = Int64.fromInt (if logit >= 0.0 then 1 else 0)
          in
            gen (i + 1, g4, incOpt :: incAcc, debt :: debtAcc, tenure :: tenAcc, segStr :: segAcc, lbl :: lblAcc)
          end
    in
      gen (0, Random.fromSeed seed, [], [], [], [], [])
    end

  fun runInDir (dir : string) : unit =
    let
      val trainRel = makeCreditRel (140, 0w101)
      val testRel = makeCreditRel (50, 0w202)

      val relTr = MlRel.fitRelTransformer {
        columns = [
          ("income", MlRel.Passthrough),
          ("debt_ratio", MlRel.Passthrough),
          ("tenure", MlRel.NumericScale),
          ("segment", MlRel.OrdinalEncode)
        ],
        target = SOME "default_risk",
        remainder = "drop"
      } trainRel

      val {x = xTrain, featureNames} = MlRel.transformRelTransformer relTr trainRel
      val {x = xTest, ...} = MlRel.transformRelTransformer relTr testRel
      val yTrain = #y (MlRel.extractSupervisedClass {features = ["debt_ratio"], target = "default_risk"} trainRel)
      val yTest = #y (MlRel.extractSupervisedClass {features = ["debt_ratio"], target = "default_risk"} testRel)

      val dCfg = MlGbdt.defaultConfig
      val gbdtCfg : MlGbdt.config = {
        nEstimators = 30,
        learningRate = 0.15,
        maxDepth = 3,
        growth = MlGbdt.DepthWise,
        splitMethod = MlGbdt.Exact,
        minChildWeight = 1.0,
        minSamplesLeaf = 2,
        regLambda = 1.0,
        regAlpha = 0.0,
        minSplitGain = 0.0,
        subsample = 1.0,
        colsampleByTree = 1.0,
        colsampleByLevel = 1.0,
        categoricalFeatures = [3],
        monotonicConstraints = SOME (Vector.fromList [0, 1, 0, 0]),
        interactionConstraints = NONE,
        earlyStoppingRounds = NONE,
        valFraction = #valFraction dCfg,
        seed = 0w42
      }
      val model = MlGbdt.fitClassifier gbdtCfg (xTrain, yTrain)
      val yPred = MlGbdt.predictClassifier model xTest
      val proba = MlGbdt.predictProba model xTest
      val posProb = Tensor.slice (proba, [Tensor.All, Tensor.Idx 1])

      val acc = MlMetrics.accuracy {yTrue = yTest, yPred = yPred, sampleWeight = NONE}
      val auc = MlMetrics.rocAuc {yTrue = yTest, yScore = posProb}
      val () = need (acc >= 0.80, "test accuracy too low: " ^ fmt3 acc)
      val () = need (auc >= 0.88, "test ROC AUC too low: " ^ fmt3 auc)

      (* Verify monotonic constraint on debt_ratio (feature 1) *)
      val probe = Tensor.fromList TensorDtype.f64 ([5, 4], [
        60.0, 0.10, 0.0, 1.0,
        60.0, 0.30, 0.0, 1.0,
        60.0, 0.50, 0.0, 1.0,
        60.0, 0.70, 0.0, 1.0,
        60.0, 0.90, 0.0, 1.0
      ])
      val probeRaw = MlGbdt.predictRawClassifier model probe
      val () = need (
        List.all (fn i => Tensor.get (probeRaw, [i]) <= Tensor.get (probeRaw, [i + 1]) + 1.0e~12) [0, 1, 2, 3],
        "monotonicity violated on debt_ratio")

      (* Exact TreeSHAP + local additivity verification (including NaN rows) *)
      val shapExpl = MlExplain.treeShapGbdtClassifier MlExplain.TreePathDependent model xTest
      val rawTest = MlGbdt.predictRawClassifier model xTest
      val baseVal = Tensor.item (#baseValues shapExpl)
      val nTest = Tensor.dim (xTest, 0)
      val nFeat = Tensor.dim (xTest, 1)
      val () =
        let
          fun chkRow i =
            if i >= nTest then ()
            else
              let
                fun sumPhi (j, acc) =
                  if j >= nFeat then acc
                  else sumPhi (j + 1, acc + Tensor.get (#values shapExpl, [i, j]))
                val recon = baseVal + sumPhi (0, 0.0)
                val target = Tensor.get (rawTest, [i])
                val tol = 1.0e~10 * (1.0 + Real.abs target)
              in
                need (Real.abs (recon - target) <= tol, "TreeSHAP conservation failed at row " ^ Int.toString i);
                chkRow (i + 1)
              end
        in
          chkRow 0
        end

      (* Attach predictions and SHAP attributions onto Rel.t *)
      val testOutRel =
        MlRel.attachShapValues
          {prefix = "shap_", featureNames = Vector.foldr op :: [] featureNames}
          shapExpl
          (MlRel.attachPredictions "pred_risk" yPred testRel)
      val () = need (Rel.hasCol (testOutRel, "shap_debt_ratio") andalso Rel.nrows testOutRel = nTest,
                     "attached SHAP columns missing in Rel.t")

      (* XGBoost JSON round-trip *)
      val xgbJson = MlXgboostJson.encodeClassifier model
      val modelRt = MlXgboostJson.decodeClassifier MlError.defaultLimits xgbJson
      val probaRt = MlGbdt.predictProba modelRt xTest
      val () = need (Tensor.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false} (proba, probaRt),
                     "XGBoost JSON round-trip mismatch")
      val () = writeText (OS.Path.concat (dir, "gbdt_credit.xgb.json"), xgbJson)

      (* Diagnostic Plots: Waterfall + ROC Curve -> SVG (use finite row 1 for waterfall featureValues) *)
      val shapOpts : MlPlot.plot_opts = {
        title = SOME "Sample 1 TreeSHAP Waterfall",
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 380.0,
        heightPt = 260.0,
        theme = MlPlotTheme.shapTheme
      }
      val wfFig = MlPlot.shapWaterfallPlot shapOpts {
        baseValue = baseVal,
        shapValues = Tensor.slice (#values shapExpl, [Tensor.Idx 1, Tensor.All]),
        featureValues = SOME (Tensor.slice (xTest, [Tensor.Idx 1, Tensor.All])),
        featureNames = SOME featureNames,
        maxDisplay = 4
      }
      val rocOpts : MlPlot.plot_opts = {
        title = SOME "Test ROC Curve",
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 340.0,
        heightPt = 260.0,
        theme = MlPlotTheme.publication
      }
      val rocFig = MlPlot.rocCurvePlot rocOpts {
        yTrue = yTest,
        yScore = posProb,
        label = SOME "HistGBDT"
      }
      val fig = VizFigure.row 12.0 [wfFig, rocFig]
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) fig))
      val () = need (String.isSubstring "<svg" svgStr, "invalid SVG output")
      val () = writeText (OS.Path.concat (dir, "gbdt_treeshap_roc.svg"), svgStr)
    in
      print ("=== GBDT Tabular + TreeSHAP + XGBoost JSON ===\n"
        ^ "  Test accuracy = " ^ fmt3 acc ^ ", ROC AUC = " ^ fmt3 auc ^ "\n"
        ^ "  Wrote gbdt_credit.xgb.json & gbdt_treeshap_roc.svg to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: gbdt_tabular_treeshap [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "gbdt_tabular_treeshap OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "gbdt_tabular_treeshap OK!\n")
end
