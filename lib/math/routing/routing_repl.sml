(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `RoutingModel.t`.

   Implements: ROUTING_REPL *)
structure RoutingRepl :> ROUTING_REPL =
struct
  val currentOpts : RoutingPretty.print_options ref = ref RoutingPretty.defaultOptions

  fun setPrintOptions (opts : RoutingPretty.print_options) : unit =
    currentOpts := opts

  fun getPrintOptions () : RoutingPretty.print_options = !currentOpts

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : RoutingPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyModel (depth : int) () (m : RoutingModel.t) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOpts
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (RoutingPretty.modelDoc opts m) end

  fun installPrinters () : unit =
    Compiler.addPrettyPrinter prettyModel

  val () = installPrinters ()
end
