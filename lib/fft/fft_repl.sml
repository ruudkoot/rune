(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   FFT plans, wavelet packet trees, streaming convolution/STFT
   state, NUFFT plans, and Chirp-Z plans.

   Implements: FFT_REPL *)
structure FftRepl :> FFT_REPL =
struct
  val replOptions : FftPretty.print_options ref = ref FftPretty.defaultOptions

  fun setPrintOptions (opts : FftPretty.print_options) : unit =
    replOptions := opts

  fun getPrintOptions () : FftPretty.print_options = !replOptions

  val dots : Compiler.pretty =
    Compiler.PrettyBlock
      (0, false, [Compiler.ContextProperty ("role", "repl.ui")],
       [Compiler.PrettyString "..."])

  fun effWidth (opts : FftPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyC128Plan (depth : int) () (pl : FftPlan.c128_plan) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docC128Plan opts pl) end

  fun prettyRfftPlan (depth : int) () (pl : FftPlan.rfft_plan) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docRfftPlan opts pl) end

  fun prettyWpTree (depth : int) () (tree : Wavelet.wp_tree) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docWpTree opts tree) end

  fun prettyPartitionedConv (depth : int) () (st : FftConv.PartitionedConv.state) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docPartitionedConv opts st) end

  fun prettyStftAnalyzer (depth : int) () (st : Stft.StftStream.analyzer) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docStftAnalyzer opts st) end

  fun prettyStftSynthesizer (depth : int) () (st : Stft.StftStream.synthesizer) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docStftSynthesizer opts st) end

  fun prettyNufftPlan1d (depth : int) () (pl : Nufft.plan1d) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docNufftPlan1d opts pl) end

  fun prettyNufftPlan2d (depth : int) () (pl : Nufft.plan2d) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docNufftPlan2d opts pl) end

  fun prettyNufftPlan3d (depth : int) () (pl : Nufft.plan3d) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docNufftPlan3d opts pl) end

  fun prettyCztPlan (depth : int) () (pl : Harmonic.czt_plan) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in PrettyRepl.unitDocToPrettyWith (effWidth opts) (FftPretty.docCztPlan opts pl) end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyC128Plan;
     Compiler.addPrettyPrinter prettyRfftPlan;
     Compiler.addPrettyPrinter prettyWpTree;
     Compiler.addPrettyPrinter prettyPartitionedConv;
     Compiler.addPrettyPrinter prettyStftAnalyzer;
     Compiler.addPrettyPrinter prettyStftSynthesizer;
     Compiler.addPrettyPrinter prettyNufftPlan1d;
     Compiler.addPrettyPrinter prettyNufftPlan2d;
     Compiler.addPrettyPrinter prettyNufftPlan3d;
     Compiler.addPrettyPrinter prettyCztPlan)

  val () = installPrinters ()
end
