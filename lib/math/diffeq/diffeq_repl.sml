(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `lib/math/diffeq` values.

   Implements: DIFFEQ_REPL *)
structure DiffEqRepl :> DIFFEQ_REPL =
struct
  val currentOptions : DiffEqPretty.print_options ref = ref DiffEqPretty.defaultOptions

  fun setPrintOptions (opts : DiffEqPretty.print_options) : unit =
    currentOptions := opts

  fun getPrintOptions () : DiffEqPretty.print_options = !currentOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : DiffEqPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun renderDoc (depth : int) (mkDoc : DiffEqPretty.print_options -> unit Pretty.doc) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (mkDoc opts) end

  fun prettyIvp depth () s = renderDoc depth (fn opts => DiffEqPretty.docIvp opts s)
  fun prettyDae depth () s = renderDoc depth (fn opts => DiffEqPretty.docDae opts s)
  fun prettyBvp depth () s = renderDoc depth (fn opts => DiffEqPretty.docBvp opts s)
  fun prettySlEigenpair depth () r = renderDoc depth (fn opts => DiffEqPretty.docSlEigenpair opts r)
  fun prettyIntEq depth () s = renderDoc depth (fn opts => DiffEqPretty.docIntEq opts s)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyIvp;
     Compiler.addPrettyPrinter prettyDae;
     Compiler.addPrettyPrinter prettyBvp;
     Compiler.addPrettyPrinter prettySlEigenpair;
     Compiler.addPrettyPrinter prettyIntEq)

  val () = installPrinters ()
end
