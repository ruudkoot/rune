(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `lib/math/interp` values.

   Implements: INTERP_REPL *)
structure InterpRepl :> INTERP_REPL =
struct
  val currentOptions : InterpPretty.print_options ref = ref InterpPretty.defaultOptions

  fun setPrintOptions (opts : InterpPretty.print_options) : unit =
    currentOptions := opts

  fun getPrintOptions () : InterpPretty.print_options = !currentOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : InterpPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun renderDoc (depth : int) (mkDoc : InterpPretty.print_options -> unit Pretty.doc) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !currentOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (mkDoc opts) end

  fun pretty1d depth () p = renderDoc depth (fn opts => InterpPretty.doc1d opts p)
  fun prettyGrid depth () g = renderDoc depth (fn opts => InterpPretty.docGrid opts g)
  fun prettyScattered depth () s = renderDoc depth (fn opts => InterpPretty.docScattered opts s)
  fun prettyCurve depth () c = renderDoc depth (fn opts => InterpPretty.docCurve opts c)
  fun prettySurface depth () s = renderDoc depth (fn opts => InterpPretty.docSurface opts s)
  fun prettyCheb1d depth () p = renderDoc depth (fn opts => InterpPretty.docCheb1d opts p)
  fun prettyCheb2d depth () p = renderDoc depth (fn opts => InterpPretty.docCheb2d opts p)
  fun prettyRational depth () r = renderDoc depth (fn opts => InterpPretty.docRational opts r)
  fun prettyRationalComplex depth () r = renderDoc depth (fn opts => InterpPretty.docRationalComplex opts r)

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter pretty1d;
     Compiler.addPrettyPrinter prettyGrid;
     Compiler.addPrettyPrinter prettyScattered;
     Compiler.addPrettyPrinter prettyCurve;
     Compiler.addPrettyPrinter prettySurface;
     Compiler.addPrettyPrinter prettyCheb1d;
     Compiler.addPrettyPrinter prettyCheb2d;
     Compiler.addPrettyPrinter prettyRational;
     Compiler.addPrettyPrinter prettyRationalComplex)

  val () = installPrinters ()
end
