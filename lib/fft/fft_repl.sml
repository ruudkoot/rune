(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   FFT plans, NTT moduli, wavelet packet trees, streaming convolution/STFT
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

  fun utf8Cols (s : string) : int =
    let
      val n = String.size s
      fun lp (i, cols) =
        if i >= n then cols
        else
          let val b = Char.ord (String.sub (s, i))
          in
            if b >= 128 andalso b < 192 then lp (i + 1, cols)
            else lp (i + 1, cols + 1)
          end
    in
      lp (0, 0)
    end

  fun textNode (s : string) : Compiler.pretty =
    let
      val w = utf8Cols s
    in
      if w = String.size s then Compiler.PrettyString s
      else Compiler.PrettyStringWithWidth (s, w)
    end

  fun unitDocToPretty (width : int) (doc : unit Pretty.doc) : Compiler.pretty =
    let
      val pieces = Pretty.layout width doc
      fun spaces n = if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")
      fun loop ([], acc) = Compiler.PrettyBlock (0, true, [], List.rev acc)
        | loop (p :: ps, acc) =
            (case p of
               Pretty.Text s => loop (ps, textNode s :: acc)
             | Pretty.Newline ind =>
                 let
                   val acc' = Compiler.PrettyLineBreak :: acc
                   val acc'' =
                     if ind > 0 then Compiler.PrettyString (spaces ind) :: acc'
                     else acc'
                 in
                   loop (ps, acc'')
                 end
             | Pretty.Begin _ => loop (ps, acc)
             | Pretty.End => loop (ps, acc))
    in
      loop (pieces, [])
    end

  fun effWidth (opts : FftPretty.print_options) : int =
    Int.max (20, Int.min (#lineWidth opts, !Compiler.lineLength))

  fun prettyC128Plan (depth : int) () (pl : FftPlan.c128_plan) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docC128Plan opts pl) end

  fun prettyRfftPlan (depth : int) () (pl : FftPlan.rfft_plan) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docRfftPlan opts pl) end

  fun prettyNttModulus (depth : int) () (m : Ntt.modulus) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docNttModulus opts m) end

  fun prettyWpTree (depth : int) () (tree : Wavelet.wp_tree) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docWpTree opts tree) end

  fun prettyPartitionedConv (depth : int) () (st : FftConv.PartitionedConv.state) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docPartitionedConv opts st) end

  fun prettyStftAnalyzer (depth : int) () (st : Stft.StftStream.analyzer) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docStftAnalyzer opts st) end

  fun prettyStftSynthesizer (depth : int) () (st : Stft.StftStream.synthesizer) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docStftSynthesizer opts st) end

  fun prettyNufftPlan1d (depth : int) () (pl : Nufft.plan1d) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docNufftPlan1d opts pl) end

  fun prettyNufftPlan2d (depth : int) () (pl : Nufft.plan2d) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docNufftPlan2d opts pl) end

  fun prettyNufftPlan3d (depth : int) () (pl : Nufft.plan3d) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docNufftPlan3d opts pl) end

  fun prettyCztPlan (depth : int) () (pl : Harmonic.czt_plan) : Compiler.pretty =
    if depth <= 0 then dots
    else
      let val opts = !replOptions
      in unitDocToPretty (effWidth opts) (FftPretty.docCztPlan opts pl) end

  fun installPrinters () : unit =
    (Compiler.addPrettyPrinter prettyC128Plan;
     Compiler.addPrettyPrinter prettyRfftPlan;
     Compiler.addPrettyPrinter prettyNttModulus;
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
