(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   opaque machine learning model types in `lib/ml`.

   Implements: ML_REPL *)
structure MlRepl :> ML_REPL =
struct
  val replOptions : MlPretty.print_options ref = ref MlPretty.defaultOptions

  fun setPrintOptions (opts : MlPretty.print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : MlPretty.print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : MlPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun renderDoc (opts : MlPretty.print_options) (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (effWidth opts) doc

  fun fmtRealFixed (prec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val p = Int.max (0, Int.min (12, prec))
        val ax = Real.abs x
        val eff = if ax < 0.5e~14 then 0.0 else x
        val raw =
          if Real.== (eff, 0.0) then
            if p = 0 then "0" else "0." ^ CharVector.tabulate (p, fn _ => #"0")
          else if ax >= 1.0e7 orelse (ax > 0.0 andalso ax < 1.0e~4) then
            Real.fmt (StringCvt.SCI (SOME p)) eff
          else
            Real.fmt (StringCvt.FIX (SOME p)) eff
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun forestSubOpts (opts : MlPretty.print_options) : MlPretty.print_options =
    {
      precision = #precision opts,
      maxRows = Int.min (#maxRows opts, 5),
      maxDepth = #maxDepth opts,
      lineWidth = #lineWidth opts,
      unicode = #unicode opts
    }

  fun docRfClassifier (opts : MlPretty.print_options) (m : MlTree.rf_classifier) : unit Pretty.doc =
    let
      val info = MlTree.rfClassifierTrees m
      val nTrees = Vector.length (#trees info)
      val nClasses = Tensor.size (#classes info)
      val nFeat = #nFeatures info
      val oobStr =
        case MlTree.rfClassifierOobScore m of
          NONE => "none"
        | SOME s => fmtRealFixed (#precision opts) s
      val hdr =
        Pretty.text (
          "RandomForestClassifier(n_trees=" ^ Int.toString nTrees
          ^ ", n_classes=" ^ Int.toString nClasses
          ^ ", n_features=" ^ Int.toString nFeat
          ^ ", oob_score=" ^ oobStr ^ ")")
      val impDoc = MlPretty.docFeatureImportances (forestSubOpts opts)
        {names = NONE, importances = MlTree.rfClassifierImportances m}
    in
      Pretty.concat [hdr, Pretty.hardline, impDoc]
    end

  fun docRfRegressor (opts : MlPretty.print_options) (m : MlTree.rf_regressor) : unit Pretty.doc =
    let
      val info = MlTree.rfRegressorTrees m
      val nTrees = Vector.length (#trees info)
      val nFeat = #nFeatures info
      val oobStr =
        case MlTree.rfRegressorOobScore m of
          NONE => "none"
        | SOME s => fmtRealFixed (#precision opts) s
      val hdr =
        Pretty.text (
          "RandomForestRegressor(n_trees=" ^ Int.toString nTrees
          ^ ", n_features=" ^ Int.toString nFeat
          ^ ", oob_score=" ^ oobStr ^ ")")
      val impDoc = MlPretty.docFeatureImportances (forestSubOpts opts)
        {names = NONE, importances = MlTree.rfRegressorImportances m}
    in
      Pretty.concat [hdr, Pretty.hardline, impDoc]
    end

  fun prettyDtClassifier (depth : int) () (m : MlTree.dt_classifier) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docDtClassifier opts m) end

  fun prettyDtRegressor (depth : int) () (m : MlTree.dt_regressor) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docDtRegressor opts m) end

  fun prettyRfClassifier (depth : int) () (m : MlTree.rf_classifier) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (docRfClassifier opts m) end

  fun prettyRfRegressor (depth : int) () (m : MlTree.rf_regressor) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (docRfRegressor opts m) end

  fun prettyGbdtClassifier (depth : int) () (m : MlGbdt.classifier_model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docGbdtClassifier opts m) end

  fun prettyGbdtRegressor (depth : int) () (m : MlGbdt.regressor_model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docGbdtRegressor opts m) end

  fun prettySvc (depth : int) () (m : MlSvm.svc_model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docSvc opts m) end

  fun prettyLogistic (depth : int) () (m : MlLinear.logistic_model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docLogistic opts m) end

  fun prettyKMeans (depth : int) () (m : MlCluster.kmeans_model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docKMeans opts m) end

  fun prettyPca (depth : int) () (m : MlDimReduce.pca_model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in renderDoc opts (MlPretty.docPca opts m) end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyDtClassifier;
     Compiler.addPrettyPrinter prettyDtRegressor;
     Compiler.addPrettyPrinter prettyRfClassifier;
     Compiler.addPrettyPrinter prettyRfRegressor;
     Compiler.addPrettyPrinter prettyGbdtClassifier;
     Compiler.addPrettyPrinter prettyGbdtRegressor;
     Compiler.addPrettyPrinter prettySvc;
     Compiler.addPrettyPrinter prettyLogistic;
     Compiler.addPrettyPrinter prettyKMeans;
     Compiler.addPrettyPrinter prettyPca)

  val () = installPrinters ()
end
