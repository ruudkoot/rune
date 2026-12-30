(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   opaque statistical model types in `lib/stats`.

   Implements: STATS_REPL *)
structure StatsRepl :> STATS_REPL =
struct
  val replOptions : StatsPretty.print_options ref = ref StatsPretty.defaultOptions

  fun setPrintOptions (opts : StatsPretty.print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : StatsPretty.print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : StatsPretty.print_options) : int =
    Int.max (20, Int.min (10000, Int.min (#maxWidth opts, !Compiler.lineLength)))

  fun sanitizeName (s : string) : string =
    String.translate (fn c =>
      let val k = Char.ord c
      in
        if k = 9 orelse k = 10 orelse k = 13 then " "
        else if k < 32 orelse k = 127 then ""
        else String.str c
      end) s

  fun renderDoc (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (effWidth (!replOptions)) doc

  fun prettyOls (depth : int) () (fit : Regression.ols_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docOls (!replOptions) fit)

  fun prettyRobust (depth : int) () (fit : Regression.robust_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docRobust (!replOptions) fit)

  fun prettyQuantile (depth : int) () (fit : Regression.quantile_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docQuantile (!replOptions) fit)

  fun prettyGlm (depth : int) () (fit : Glm.glm_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docGlm (!replOptions) fit)

  fun prettyMnlogit (depth : int) () (fit : Glm.mnlogit_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docMnlogit (!replOptions) fit)

  fun prettyOrdinal (depth : int) () (fit : Glm.ordinal_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docOrdinal (!replOptions) fit)

  fun prettyTobit (depth : int) () (fit : Glm.tobit_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docTobit (!replOptions) fit)

  fun prettyHeckman (depth : int) () (fit : Glm.heckman_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docHeckman (!replOptions) fit)

  fun prettyGam (depth : int) () (fit : Gam.gam_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docGam (!replOptions) fit)

  fun prettyLmer (depth : int) () (fit : MixedEffects.lmer_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docLmer (!replOptions) fit)

  fun prettyGlmer (depth : int) () (fit : MixedEffects.glmer_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docGlmer (!replOptions) fit)

  fun prettyGee (depth : int) () (fit : MixedEffects.gee_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docGee (!replOptions) fit)

  fun prettyIv (depth : int) () (fit : Econometrics.iv_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docIv (!replOptions) fit)

  fun prettySystem (depth : int) () (fit : Econometrics.system_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docSystem (!replOptions) fit)

  fun prettyPanel (depth : int) () (fit : Econometrics.panel_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docPanel (!replOptions) fit)

  fun prettyAb (depth : int) () (fit : Econometrics.ab_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docAb (!replOptions) fit)

  fun prettyCox (depth : int) () (fit : Survival.cox_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docCox (!replOptions) fit)

  fun prettyFineGray (depth : int) () (fit : Survival.fine_gray_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docFineGray (!replOptions) fit)

  fun prettyAft (depth : int) () (fit : Survival.aft_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docAft (!replOptions) fit)

  fun prettyFrailty (depth : int) () (fit : Survival.frailty_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docFrailty (!replOptions) fit)

  fun prettyArima (depth : int) () (fit : TimeSeries.arima_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docArima (!replOptions) fit)

  fun prettyEts (depth : int) () (fit : TimeSeries.ets_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docEts (!replOptions) fit)

  fun prettyVar (depth : int) () (fit : TimeSeries.var_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docVar (!replOptions) fit)

  fun prettySvar (depth : int) () (fit : TimeSeries.svar_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docSvar (!replOptions) fit)

  fun prettyVecm (depth : int) () (fit : TimeSeries.vecm_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docVecm (!replOptions) fit)

  fun prettyGarch (depth : int) () (fit : TimeSeries.garch_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docGarch (!replOptions) fit)

  fun prettyDccGarch (depth : int) () (fit : TimeSeries.dcc_garch_fit) : Compiler.pretty =
    if depth <= 0 then dots else renderDoc (StatsPretty.docDccGarch (!replOptions) fit)

  fun prettyBayesModel (depth : int) () (model : BayesModel.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let
        val dim = BayesModel.unconstrainedDim model
        val specs = BayesModel.paramSpecs model
        fun fmtSpec ({name, bijector} : BayesModel.param_spec) : string =
          let
            val shp = Bijector.constrainedShape bijector
            val shpStr = "[" ^ String.concatWith "," (List.map Int.toString shp) ^ "]"
          in
            sanitizeName name ^ ":" ^ shpStr
          end
        val pList = String.concatWith ", " (List.map fmtSpec specs)
        val txt =
          "BayesModel(unconstrained_dim=" ^ Int.toString dim
          ^ ", params=[" ^ pList ^ "])"
      in
        renderDoc (Pretty.text txt)
      end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyOls;
     Compiler.addPrettyPrinter prettyRobust;
     Compiler.addPrettyPrinter prettyQuantile;
     Compiler.addPrettyPrinter prettyGlm;
     Compiler.addPrettyPrinter prettyMnlogit;
     Compiler.addPrettyPrinter prettyOrdinal;
     Compiler.addPrettyPrinter prettyTobit;
     Compiler.addPrettyPrinter prettyHeckman;
     Compiler.addPrettyPrinter prettyGam;
     Compiler.addPrettyPrinter prettyLmer;
     Compiler.addPrettyPrinter prettyGlmer;
     Compiler.addPrettyPrinter prettyGee;
     Compiler.addPrettyPrinter prettyIv;
     Compiler.addPrettyPrinter prettySystem;
     Compiler.addPrettyPrinter prettyPanel;
     Compiler.addPrettyPrinter prettyAb;
     Compiler.addPrettyPrinter prettyCox;
     Compiler.addPrettyPrinter prettyFineGray;
     Compiler.addPrettyPrinter prettyAft;
     Compiler.addPrettyPrinter prettyFrailty;
     Compiler.addPrettyPrinter prettyArima;
     Compiler.addPrettyPrinter prettyEts;
     Compiler.addPrettyPrinter prettyVar;
     Compiler.addPrettyPrinter prettySvar;
     Compiler.addPrettyPrinter prettyVecm;
     Compiler.addPrettyPrinter prettyGarch;
     Compiler.addPrettyPrinter prettyDccGarch;
     Compiler.addPrettyPrinter prettyBayesModel)

  val () = installPrinters ()
end
