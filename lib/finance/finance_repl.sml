(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `Money.currency`, `Money.bag`, `YieldCurve.t`, `CreditCurve.t`,
   `VolSurface.t`, `Market.t`, `Legal.book`, `Contract.t`, `Instrument.t`,
   and `MonteCarlo.scenario_cube`.

   Implements: FINANCE_REPL *)
structure FinanceRepl :> FINANCE_REPL =
struct
  val replOptions : FinancePretty.print_options ref = ref FinancePretty.defaultOptions

  fun setPrintOptions (opts : FinancePretty.print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : FinancePretty.print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : FinancePretty.print_options) : int =
    Int.max (20, Int.min (#maxWidth opts, !Compiler.lineLength))

  fun renderDoc (doc : unit Pretty.doc) : Compiler.pretty =
    PrettyRepl.unitDocToPrettyWith (effWidth (!replOptions)) doc

  fun prettyCurrency (depth : int) () (c : Money.currency) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docCurrency (!replOptions) c)

  fun prettyAmount (depth : int) () (a : Money.amount) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docAmount (!replOptions) a)

  fun prettyBag (depth : int) () (b : Money.bag) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docBag (!replOptions) b)

  fun prettyYieldCurve (depth : int) () (yc : YieldCurve.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docYieldCurve (!replOptions) yc)

  fun prettyCreditCurve (depth : int) () (cc : CreditCurve.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docCreditCurve (!replOptions) cc)

  fun prettyVolSurface (depth : int) () (vs : VolSurface.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docVolSurface (!replOptions) vs)

  fun prettyMarket (depth : int) () (m : Market.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docMarket (!replOptions) m)

  fun prettyLegalBook (depth : int) () (b : Legal.book) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docLegalBook (!replOptions) b)

  fun prettyContract (depth : int) () (c : Contract.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docContract (!replOptions) c)

  fun prettyInstrument (depth : int) () (inst : Instrument.t) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docInstrument (!replOptions) inst)

  fun prettyScenarioCube (depth : int) () (cube : MonteCarlo.scenario_cube) : Compiler.pretty =
    if depth <= 0 then dots
    else renderDoc (FinancePretty.docScenarioCube (!replOptions) cube)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyCurrency;
     Compiler.addPrettyPrinter prettyBag;
     Compiler.addPrettyPrinter prettyYieldCurve;
     Compiler.addPrettyPrinter prettyCreditCurve;
     Compiler.addPrettyPrinter prettyVolSurface;
     Compiler.addPrettyPrinter prettyMarket;
     Compiler.addPrettyPrinter prettyLegalBook;
     Compiler.addPrettyPrinter prettyContract;
     Compiler.addPrettyPrinter prettyInstrument;
     Compiler.addPrettyPrinter prettyScenarioCube)

  val () = installPrinters ()
end
