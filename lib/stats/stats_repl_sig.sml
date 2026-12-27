(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   opaque statistical model types in `lib/stats`.

   When `lib/stats` is loaded in `rune-repl`, `StatsRepl` automatically installs
   custom pretty-printers for `Regression`, `Glm`, `Gam`, `MixedEffects`,
   `Econometrics`, `Survival`, `TimeSeries`, and `BayesModel` opaque model types.
   In batch programs compiled by `rune`, printer registration is a zero-cost no-op.

   Area: Numerical computing and statistics

   Equivalents: R `summary()`; Python `statsmodels` summary tables;
   Poly/ML `PolyML.addPrettyPrinter`; `PrettyRepl`. *)
signature STATS_REPL =
sig
  (* Global mutable reference holding the active REPL statistics print options. *)
  val replOptions : StatsPretty.print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : StatsPretty.print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> StatsPretty.print_options

  (* `prettyOls depth args fit` formats `Regression.ols_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyOls : int -> unit -> Regression.ols_fit -> Compiler.pretty

  (* `prettyRobust depth args fit` formats `Regression.robust_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyRobust : int -> unit -> Regression.robust_fit -> Compiler.pretty

  (* `prettyQuantile depth args fit` formats `Regression.quantile_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyQuantile : int -> unit -> Regression.quantile_fit -> Compiler.pretty

  (* `prettyGlm depth args fit` formats `Glm.glm_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyGlm : int -> unit -> Glm.glm_fit -> Compiler.pretty

  (* `prettyMnlogit depth args fit` formats `Glm.mnlogit_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyMnlogit : int -> unit -> Glm.mnlogit_fit -> Compiler.pretty

  (* `prettyOrdinal depth args fit` formats `Glm.ordinal_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyOrdinal : int -> unit -> Glm.ordinal_fit -> Compiler.pretty

  (* `prettyTobit depth args fit` formats `Glm.tobit_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyTobit : int -> unit -> Glm.tobit_fit -> Compiler.pretty

  (* `prettyHeckman depth args fit` formats `Glm.heckman_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyHeckman : int -> unit -> Glm.heckman_fit -> Compiler.pretty

  (* `prettyGam depth args fit` formats `Gam.gam_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyGam : int -> unit -> Gam.gam_fit -> Compiler.pretty

  (* `prettyLmer depth args fit` formats `MixedEffects.lmer_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyLmer : int -> unit -> MixedEffects.lmer_fit -> Compiler.pretty

  (* `prettyGlmer depth args fit` formats `MixedEffects.glmer_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyGlmer : int -> unit -> MixedEffects.glmer_fit -> Compiler.pretty

  (* `prettyGee depth args fit` formats `MixedEffects.gee_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyGee : int -> unit -> MixedEffects.gee_fit -> Compiler.pretty

  (* `prettyIv depth args fit` formats `Econometrics.iv_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyIv : int -> unit -> Econometrics.iv_fit -> Compiler.pretty

  (* `prettySystem depth args fit` formats `Econometrics.system_fit` for `Compiler.addPrettyPrinter`. *)
  val prettySystem : int -> unit -> Econometrics.system_fit -> Compiler.pretty

  (* `prettyPanel depth args fit` formats `Econometrics.panel_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyPanel : int -> unit -> Econometrics.panel_fit -> Compiler.pretty

  (* `prettyAb depth args fit` formats `Econometrics.ab_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyAb : int -> unit -> Econometrics.ab_fit -> Compiler.pretty

  (* `prettyCox depth args fit` formats `Survival.cox_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyCox : int -> unit -> Survival.cox_fit -> Compiler.pretty

  (* `prettyFineGray depth args fit` formats `Survival.fine_gray_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyFineGray : int -> unit -> Survival.fine_gray_fit -> Compiler.pretty

  (* `prettyAft depth args fit` formats `Survival.aft_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyAft : int -> unit -> Survival.aft_fit -> Compiler.pretty

  (* `prettyFrailty depth args fit` formats `Survival.frailty_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyFrailty : int -> unit -> Survival.frailty_fit -> Compiler.pretty

  (* `prettyArima depth args fit` formats `TimeSeries.arima_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyArima : int -> unit -> TimeSeries.arima_fit -> Compiler.pretty

  (* `prettyEts depth args fit` formats `TimeSeries.ets_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyEts : int -> unit -> TimeSeries.ets_fit -> Compiler.pretty

  (* `prettyVar depth args fit` formats `TimeSeries.var_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyVar : int -> unit -> TimeSeries.var_fit -> Compiler.pretty

  (* `prettySvar depth args fit` formats `TimeSeries.svar_fit` for `Compiler.addPrettyPrinter`. *)
  val prettySvar : int -> unit -> TimeSeries.svar_fit -> Compiler.pretty

  (* `prettyVecm depth args fit` formats `TimeSeries.vecm_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyVecm : int -> unit -> TimeSeries.vecm_fit -> Compiler.pretty

  (* `prettyGarch depth args fit` formats `TimeSeries.garch_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyGarch : int -> unit -> TimeSeries.garch_fit -> Compiler.pretty

  (* `prettyDccGarch depth args fit` formats `TimeSeries.dcc_garch_fit` for `Compiler.addPrettyPrinter`. *)
  val prettyDccGarch : int -> unit -> TimeSeries.dcc_garch_fit -> Compiler.pretty

  (* `prettyBayesModel depth args model` formats `BayesModel.t` for `Compiler.addPrettyPrinter`. *)
  val prettyBayesModel : int -> unit -> BayesModel.t -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/stats`. *)
  val installPrinters : unit -> unit
end
