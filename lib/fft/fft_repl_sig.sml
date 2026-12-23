(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   FFT plans, NTT moduli, wavelet packet trees, streaming convolution/STFT
   state, NUFFT plans, and Chirp-Z plans.

   When `lib/fft` is loaded in `rune-repl`, `FftRepl` installs custom
   pretty-printers automatically. In batch programs compiled by `rune`,
   printer registration is a zero-cost no-op.

   Equivalents: NumPy/SciPy/PyWavelets/FINUFFT REPL `__repr__` formatters.

   Area: Mathematics, time, and finance *)
signature FFT_REPL =
sig
  (* Global mutable reference holding the active REPL display options for `lib/fft` values. *)
  val replOptions : FftPretty.print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : FftPretty.print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> FftPretty.print_options

  (* `prettyC128Plan depth args plan` formats `FftPlan.c128_plan` for `Compiler.addPrettyPrinter`. *)
  val prettyC128Plan : int -> unit -> FftPlan.c128_plan -> Compiler.pretty

  (* `prettyRfftPlan depth args plan` formats `FftPlan.rfft_plan` for `Compiler.addPrettyPrinter`. *)
  val prettyRfftPlan : int -> unit -> FftPlan.rfft_plan -> Compiler.pretty

  (* `prettyNttModulus depth args m` formats `Ntt.modulus` for `Compiler.addPrettyPrinter`. *)
  val prettyNttModulus : int -> unit -> Ntt.modulus -> Compiler.pretty

  (* `prettyWpTree depth args tree` formats `Wavelet.wp_tree` for `Compiler.addPrettyPrinter`. *)
  val prettyWpTree : int -> unit -> Wavelet.wp_tree -> Compiler.pretty

  (* `prettyPartitionedConv depth args st` formats `FftConv.PartitionedConv.state` for `Compiler.addPrettyPrinter`. *)
  val prettyPartitionedConv : int -> unit -> FftConv.PartitionedConv.state -> Compiler.pretty

  (* `prettyStftAnalyzer depth args st` formats `Stft.StftStream.analyzer` for `Compiler.addPrettyPrinter`. *)
  val prettyStftAnalyzer : int -> unit -> Stft.StftStream.analyzer -> Compiler.pretty

  (* `prettyStftSynthesizer depth args st` formats `Stft.StftStream.synthesizer` for `Compiler.addPrettyPrinter`. *)
  val prettyStftSynthesizer : int -> unit -> Stft.StftStream.synthesizer -> Compiler.pretty

  (* `prettyNufftPlan1d depth args plan` formats `Nufft.plan1d` for `Compiler.addPrettyPrinter`. *)
  val prettyNufftPlan1d : int -> unit -> Nufft.plan1d -> Compiler.pretty

  (* `prettyNufftPlan2d depth args plan` formats `Nufft.plan2d` for `Compiler.addPrettyPrinter`. *)
  val prettyNufftPlan2d : int -> unit -> Nufft.plan2d -> Compiler.pretty

  (* `prettyNufftPlan3d depth args plan` formats `Nufft.plan3d` for `Compiler.addPrettyPrinter`. *)
  val prettyNufftPlan3d : int -> unit -> Nufft.plan3d -> Compiler.pretty

  (* `prettyCztPlan depth args plan` formats `Harmonic.czt_plan` for `Compiler.addPrettyPrinter`. *)
  val prettyCztPlan : int -> unit -> Harmonic.czt_plan -> Compiler.pretty

  (* `installPrinters ()` registers all eleven `lib/fft` `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
