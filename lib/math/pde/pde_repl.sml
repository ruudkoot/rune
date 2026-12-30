(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `lib/math/pde` values.

   Implements: PDE_REPL *)
structure PdeRepl :> PDE_REPL =
struct
  val currentOptions : PdePretty.print_options ref = ref PdePretty.defaultOptions

  fun setPrintOptions (opts : PdePretty.print_options) : unit =
    currentOptions := opts

  fun getPrintOptions () : PdePretty.print_options = !currentOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : PdePretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun renderDoc (depth : int) (mkDoc : PdePretty.print_options -> unit Pretty.doc) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (mkDoc opts) end

  fun pretty1dMol depth () s = renderDoc depth (fn opts => PdePretty.doc1dMol opts s)
  fun prettyHyperbolic depth () s = renderDoc depth (fn opts => PdePretty.docHyperbolic opts s)
  fun pretty2dMol depth () s = renderDoc depth (fn opts => PdePretty.doc2dMol opts s)
  fun prettyElliptic2d depth () r = renderDoc depth (fn opts => PdePretty.docElliptic2d opts r)
  fun prettyElliptic3d depth () r = renderDoc depth (fn opts => PdePretty.docElliptic3d opts r)
  fun prettyFem2d depth () s = renderDoc depth (fn opts => PdePretty.docFem2d opts s)
  fun prettyBlackScholes depth () r = renderDoc depth (fn opts => PdePretty.docBlackScholes opts r)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter pretty1dMol;
     Compiler.addPrettyPrinter prettyHyperbolic;
     Compiler.addPrettyPrinter pretty2dMol;
     Compiler.addPrettyPrinter prettyElliptic2d;
     Compiler.addPrettyPrinter prettyElliptic3d;
     Compiler.addPrettyPrinter prettyFem2d;
     Compiler.addPrettyPrinter prettyBlackScholes)

  val () = installPrinters ()
end
