(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   opaque machine learning model types in `lib/ml`.

   When `lib/ml` is loaded in `rune-repl`, `MlRepl` automatically installs
   custom pretty-printers for `MlTree.dt_classifier`, `MlTree.dt_regressor`,
   `MlTree.rf_classifier`, `MlTree.rf_regressor`, `MlGbdt.classifier_model`,
   `MlGbdt.regressor_model`, `MlSvm.svc_model`, `MlLinear.logistic_model`,
   `MlCluster.kmeans_model`, and `MlDimReduce.pca_model`. In batch programs
   compiled by `rune`, printer registration is a zero-cost no-op.

   Area: Machine learning, NLP, and vision

   Equivalents: scikit-learn `__repr__` / HTML estimator diagrams;
   Poly/ML `PolyML.addPrettyPrinter`; `PrettyRepl`. *)
signature ML_REPL =
sig
  (* Global mutable reference holding the active REPL ML print options. *)
  val replOptions : MlPretty.print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : MlPretty.print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> MlPretty.print_options

  (* `prettyDtClassifier depth args model` formats `MlTree.dt_classifier` for `Compiler.addPrettyPrinter`. *)
  val prettyDtClassifier : int -> unit -> MlTree.dt_classifier -> Compiler.pretty

  (* `prettyDtRegressor depth args model` formats `MlTree.dt_regressor` for `Compiler.addPrettyPrinter`. *)
  val prettyDtRegressor : int -> unit -> MlTree.dt_regressor -> Compiler.pretty

  (* `prettyRfClassifier depth args model` formats `MlTree.rf_classifier` for `Compiler.addPrettyPrinter`. *)
  val prettyRfClassifier : int -> unit -> MlTree.rf_classifier -> Compiler.pretty

  (* `prettyRfRegressor depth args model` formats `MlTree.rf_regressor` for `Compiler.addPrettyPrinter`. *)
  val prettyRfRegressor : int -> unit -> MlTree.rf_regressor -> Compiler.pretty

  (* `prettyGbdtClassifier depth args model` formats `MlGbdt.classifier_model` for `Compiler.addPrettyPrinter`. *)
  val prettyGbdtClassifier : int -> unit -> MlGbdt.classifier_model -> Compiler.pretty

  (* `prettyGbdtRegressor depth args model` formats `MlGbdt.regressor_model` for `Compiler.addPrettyPrinter`. *)
  val prettyGbdtRegressor : int -> unit -> MlGbdt.regressor_model -> Compiler.pretty

  (* `prettySvc depth args model` formats `MlSvm.svc_model` for `Compiler.addPrettyPrinter`. *)
  val prettySvc : int -> unit -> MlSvm.svc_model -> Compiler.pretty

  (* `prettyLogistic depth args model` formats `MlLinear.logistic_model` for `Compiler.addPrettyPrinter`. *)
  val prettyLogistic : int -> unit -> MlLinear.logistic_model -> Compiler.pretty

  (* `prettyKMeans depth args model` formats `MlCluster.kmeans_model` for `Compiler.addPrettyPrinter`. *)
  val prettyKMeans : int -> unit -> MlCluster.kmeans_model -> Compiler.pretty

  (* `prettyPca depth args model` formats `MlDimReduce.pca_model` for `Compiler.addPrettyPrinter`. *)
  val prettyPca : int -> unit -> MlDimReduce.pca_model -> Compiler.pretty

  (* `installPrinters ()` re-installs all ten `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
