(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `CpModel.t`.

   Implements: CPSAT_REPL *)
structure CpSatRepl :> CPSAT_REPL =
struct
  val currentOpts : CpSatPretty.print_options ref = ref CpSatPretty.defaultOptions

  fun setPrintOptions (opts : CpSatPretty.print_options) : unit =
    currentOpts := opts

  fun getPrintOptions () : CpSatPretty.print_options = !currentOpts

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : CpSatPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyModel (depth : int) () (m : CpModel.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOpts
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (CpSatPretty.modelDoc opts m) end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyModel

  val () = installPrinters ()
end
