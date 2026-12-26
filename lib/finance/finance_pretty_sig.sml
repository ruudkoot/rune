(* Pretty-printing documents and summaries for monetary values, term structures,
   volatility surfaces, market environments, contracts, instruments, and Monte Carlo
   scenario cubes in `lib/finance`.

   Area: Mathematics, time, and finance

   Equivalents: `QuantLib` stream formatters; `OpenGamma Strata` value printers. *)
signature FINANCE_PRETTY =
sig
  (* Formatting options controlling numeric precision, row truncation, width, and ASCII vs Unicode separators. *)
  type print_options = {
    precision : int,
    maxRows : int,
    maxWidth : int,
    showDetails : bool,
    ascii : bool
  }

  (* Default print options (`precision = 4`, `maxRows = 12`, `maxWidth = 80`, `showDetails = true`, `ascii = false`). *)
  val defaultOptions : print_options

  (* `docCurrency opts c` formats ISO 4217 currency `c` as a `unit Pretty.doc`.

     Example: `render 80 (docCurrency defaultOptions Money.usd) = "USD"` *)
  val docCurrency : print_options -> Money.currency -> unit Pretty.doc

  (* `docAmount opts a` formats currency-tagged monetary amount `a` as a `unit Pretty.doc`. *)
  val docAmount : print_options -> Money.amount -> unit Pretty.doc

  (* `docBag opts b` formats multi-currency cash bag `b` as a `unit Pretty.doc`. *)
  val docBag : print_options -> Money.bag -> unit Pretty.doc

  (* `docYieldCurve opts yc` formats yield term structure `yc` summary and pillar preview as a `unit Pretty.doc`. *)
  val docYieldCurve : print_options -> YieldCurve.t -> unit Pretty.doc

  (* `docCreditCurve opts cc` formats credit survival curve `cc` summary and hazard knots as a `unit Pretty.doc`. *)
  val docCreditCurve : print_options -> CreditCurve.t -> unit Pretty.doc

  (* `docVolSurface opts vs` formats implied volatility surface `vs` summary as a `unit Pretty.doc`. *)
  val docVolSurface : print_options -> VolSurface.t -> unit Pretty.doc

  (* `docMarket opts m` formats point-in-time market snapshot `m` summary as a `unit Pretty.doc`. *)
  val docMarket : print_options -> Market.t -> unit Pretty.doc

  (* `docLegalBook opts b` formats legal agreement repository `b` as a `unit Pretty.doc`. *)
  val docLegalBook : print_options -> Legal.book -> unit Pretty.doc

  (* `docContract opts c` formats contract combinator `c` depth, node count, currencies, and horizon as a `unit Pretty.doc`. *)
  val docContract : print_options -> Contract.t -> unit Pretty.doc

  (* `docInstrument opts inst` formats financial instrument `inst` summary as a `unit Pretty.doc`. *)
  val docInstrument : print_options -> Instrument.t -> unit Pretty.doc

  (* `docScenarioCube opts cube` formats simulated Monte Carlo `scenario_cube` dimensions as a `unit Pretty.doc`. *)
  val docScenarioCube : print_options -> MonteCarlo.scenario_cube -> unit Pretty.doc

  (* `render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

     Example: `render 80 (Pretty.text "finance") = "finance"` *)
  val render : int -> unit Pretty.doc -> string
end
