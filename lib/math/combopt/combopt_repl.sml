(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for `SetCover.model`.

   Implements: COMBOPT_REPL *)
structure CombOptRepl :> COMBOPT_REPL =
struct
  val currentOpts : CombOptPretty.print_options ref = ref CombOptPretty.defaultOptions

  fun setPrintOptions (opts : CombOptPretty.print_options) : unit =
    currentOpts := opts

  fun getPrintOptions () : CombOptPretty.print_options = !currentOpts

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : CombOptPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettySetCoverModel (depth : int) () (m : SetCover.model) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOpts
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (CombOptPretty.setCoverModelDoc opts m) end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettySetCoverModel

  val () = installPrinters ()
end
