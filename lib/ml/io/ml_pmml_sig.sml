(* Pure-SML DMG PMML 4.4 XML exporter (`xmlns="http://www.dmg.org/PMML-4_4"`,
   `version="4.4"`) built over `lib/xml`.

   External equivalents: `sklearn2pmml`, R `pmml`, `jpmml`.

   Area: Machine learning, NLP, and vision *)
signature ML_PMML =
sig
  (* DMG PMML 4.4 XML namespace URI (`"http://www.dmg.org/PMML-4_4"`). *)
  val pmmlNamespace : string

  (* DMG PMML schema version string (`"4.4"`). *)
  val pmmlVersion : string

  (* `exportLinearRegression spec model` exports `model` as a DMG PMML 4.4 `RegressionModel` document.

     Raises: `MlError.MlError` on feature name length mismatch or non-finite parameters. *)
  val exportLinearRegression : {featureNames : string vector option, targetName : string option}
                               -> MlLinear.linear_reg_model -> Xml.document

  (* `exportLogisticRegression spec model` exports binary or multiclass `model` as a PMML 4.4 `RegressionModel`.

     Raises: `MlError.MlError` on feature name length mismatch or non-finite parameters. *)
  val exportLogisticRegression : {featureNames : string vector option, targetName : string option}
                                 -> MlLinear.logistic_model -> Xml.document

  (* `exportDecisionTree spec model` exports `model` as a PMML 4.4 `TreeModel` document.

     Raises: `MlError.MlError` on feature name mismatch or tree depth exceeding `maxPmmlDepth`. *)
  val exportDecisionTree : {featureNames : string vector option, targetName : string option}
                           -> MlTree.dt_classifier -> Xml.document

  (* `exportRandomForest spec model` exports `model` as a PMML 4.4 `MiningModel` forest ensemble.

     Raises: `MlError.MlError` on feature name mismatch or tree depth exceeding `maxPmmlDepth`. *)
  val exportRandomForest : {featureNames : string vector option, targetName : string option}
                           -> MlTree.rf_classifier -> Xml.document

  (* `exportGbdt spec model` exports `model` as a PMML 4.4 `MiningModel` gradient-boosted tree ensemble.

     Raises: `MlError.MlError` on feature name mismatch or tree depth exceeding `maxPmmlDepth`. *)
  val exportGbdt : {featureNames : string vector option, targetName : string option}
                   -> MlGbdt.classifier_model -> Xml.document

  (* `exportSvc spec model` exports `model` as a PMML 4.4 `SupportVectorMachineModel` document.

     Raises: `MlError.MlError` on `PrecomputedKernel` or feature name mismatch. *)
  val exportSvc : {featureNames : string vector option, targetName : string option}
                  -> MlSvm.svc_model -> Xml.document

  (* `exportKMeans spec model` exports `model` as a PMML 4.4 `ClusteringModel` document.

     Raises: `MlError.MlError` on feature name mismatch. *)
  val exportKMeans : {featureNames : string vector option}
                     -> MlCluster.kmeans_model -> Xml.document

  (* `exportNaiveBayes spec model` exports `model` as a PMML 4.4 `NaiveBayesModel` document.

     Raises: `MlError.MlError` on feature name mismatch. *)
  val exportNaiveBayes : {featureNames : string vector option, targetName : string option}
                         -> MlLinear.nb_model -> Xml.document

  (* `toString doc` serializes a PMML 4.4 `Xml.document` with an XML declaration. *)
  val toString : Xml.document -> string

  (* `writeFile (path, doc)` atomically writes PMML 4.4 XML document `doc` to `path`.

     Raises: `IO.Io` if `path` cannot be written. *)
  val writeFile : string * Xml.document -> unit
end
