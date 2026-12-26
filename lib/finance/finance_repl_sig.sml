(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Money.currency`, `Money.bag`, `YieldCurve.t`, `CreditCurve.t`,
   `VolSurface.t`, `Market.t`, `Legal.book`, `Contract.t`, `Instrument.t`,
   and `MonteCarlo.scenario_cube`.

   When `lib/finance` is loaded in `rune-repl`, `FinanceRepl` automatically
   installs custom pretty-printers. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: `QuantLib` IPython/Jupyter display hooks; `OpenGamma Strata` REPL printers. *)
signature FINANCE_REPL =
sig
  (* Global mutable reference holding the active REPL finance print options. *)
  val replOptions : FinancePretty.print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : FinancePretty.print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> FinancePretty.print_options

  (* `prettyCurrency depth args c` formats `Money.currency` for `Compiler.addPrettyPrinter`. *)
  val prettyCurrency : int -> unit -> Money.currency -> Compiler.pretty

  (* `prettyAmount depth args a` formats `Money.amount` as a `Compiler.pretty` tree. *)
  val prettyAmount : int -> unit -> Money.amount -> Compiler.pretty

  (* `prettyBag depth args b` formats `Money.bag` for `Compiler.addPrettyPrinter`. *)
  val prettyBag : int -> unit -> Money.bag -> Compiler.pretty

  (* `prettyYieldCurve depth args yc` formats `YieldCurve.t` for `Compiler.addPrettyPrinter`. *)
  val prettyYieldCurve : int -> unit -> YieldCurve.t -> Compiler.pretty

  (* `prettyCreditCurve depth args cc` formats `CreditCurve.t` for `Compiler.addPrettyPrinter`. *)
  val prettyCreditCurve : int -> unit -> CreditCurve.t -> Compiler.pretty

  (* `prettyVolSurface depth args vs` formats `VolSurface.t` for `Compiler.addPrettyPrinter`. *)
  val prettyVolSurface : int -> unit -> VolSurface.t -> Compiler.pretty

  (* `prettyMarket depth args m` formats `Market.t` for `Compiler.addPrettyPrinter`. *)
  val prettyMarket : int -> unit -> Market.t -> Compiler.pretty

  (* `prettyLegalBook depth args b` formats `Legal.book` for `Compiler.addPrettyPrinter`. *)
  val prettyLegalBook : int -> unit -> Legal.book -> Compiler.pretty

  (* `prettyContract depth args c` formats `Contract.t` for `Compiler.addPrettyPrinter`. *)
  val prettyContract : int -> unit -> Contract.t -> Compiler.pretty

  (* `prettyInstrument depth args inst` formats `Instrument.t` for `Compiler.addPrettyPrinter`. *)
  val prettyInstrument : int -> unit -> Instrument.t -> Compiler.pretty

  (* `prettyScenarioCube depth args cube` formats `MonteCarlo.scenario_cube` for `Compiler.addPrettyPrinter`. *)
  val prettyScenarioCube : int -> unit -> MonteCarlo.scenario_cube -> Compiler.pretty

  (* `installPrinters ()` re-installs all `Compiler.addPrettyPrinter` hooks for `lib/finance`. *)
  val installPrinters : unit -> unit
end
