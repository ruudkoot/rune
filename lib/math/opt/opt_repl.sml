(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `OptModel.t`.

   Implements: OPT_REPL *)
structure OptRepl :> OPT_REPL =
struct
  val currentOpts : OptPretty.print_options ref = ref OptPretty.defaultOptions

  fun setPrintOptions (opts : OptPretty.print_options) : unit =
    currentOpts := opts

  fun getPrintOptions () : OptPretty.print_options = !currentOpts

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : OptPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyModel (depth : int) () (m : OptModel.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOpts
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (OptPretty.modelDoc opts m) end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyModel

  val () = installPrinters ()
end
