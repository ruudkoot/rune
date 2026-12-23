# signature FFT_REPL

[Fast Fourier Transforms, Harmonic Analysis, Exact NTT, NUFFT, and Wavelets](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **FFT_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_repl\_sig.sml](../../../../lib/fft/fft_repl_sig.sml) |

## Synopsis

```sml
signature FFT_REPL
structure FftRepl :> FFT_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftRepl`](../str/FftRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for FFT plans, NTT moduli, wavelet packet trees, streaming convolution/STFT state, NUFFT plans, and Chirp-Z plans. | [lib/fft/fft\_repl.sml](../../../../lib/fft/fft_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for
FFT plans, NTT moduli, wavelet packet trees, streaming convolution/STFT
state, NUFFT plans, and Chirp-Z plans.

When `lib/fft` is loaded in `rune-repl`, [`FftRepl`](../str/FftRepl.md) installs custom
pretty-printers automatically. In batch programs compiled by `rune`,
printer registration is a zero-cost no-op.

**Equivalents** NumPy/SciPy/PyWavelets/FINUFFT REPL `__repr__` formatters.

## Interface

<pre>
signature FFT_REPL =
sig
  val <a href="#val-reploptions">replOptions</a> : FftPretty.print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : FftPretty.print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; FftPretty.print_options
  val <a href="#val-prettyc128plan">prettyC128Plan</a> : int -&gt; unit -&gt; FftPlan.c128_plan -&gt; Compiler.pretty
  val <a href="#val-prettyrfftplan">prettyRfftPlan</a> : int -&gt; unit -&gt; FftPlan.rfft_plan -&gt; Compiler.pretty
  val <a href="#val-prettynttmodulus">prettyNttModulus</a> : int -&gt; unit -&gt; Ntt.modulus -&gt; Compiler.pretty
  val <a href="#val-prettywptree">prettyWpTree</a> : int -&gt; unit -&gt; Wavelet.wp_tree -&gt; Compiler.pretty
  val <a href="#val-prettypartitionedconv">prettyPartitionedConv</a> : int -&gt; unit -&gt; FftConv.PartitionedConv.state -&gt; Compiler.pretty
  val <a href="#val-prettystftanalyzer">prettyStftAnalyzer</a> : int -&gt; unit -&gt; Stft.StftStream.analyzer -&gt; Compiler.pretty
  val <a href="#val-prettystftsynthesizer">prettyStftSynthesizer</a> : int -&gt; unit -&gt; Stft.StftStream.synthesizer -&gt; Compiler.pretty
  val <a href="#val-prettynufftplan1d">prettyNufftPlan1d</a> : int -&gt; unit -&gt; Nufft.plan1d -&gt; Compiler.pretty
  val <a href="#val-prettynufftplan2d">prettyNufftPlan2d</a> : int -&gt; unit -&gt; Nufft.plan2d -&gt; Compiler.pretty
  val <a href="#val-prettynufftplan3d">prettyNufftPlan3d</a> : int -&gt; unit -&gt; Nufft.plan3d -&gt; Compiler.pretty
  val <a href="#val-prettycztplan">prettyCztPlan</a> : int -&gt; unit -&gt; Harmonic.czt_plan -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : FftPretty.print_options ref
```

Global mutable reference holding the active REPL display options for `lib/fft` values.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : FftPretty.print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> FftPretty.print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettyc128plan"></a>`prettyC128Plan`

```sml
val prettyC128Plan : int -> unit -> FftPlan.c128_plan -> Compiler.pretty
```

`prettyC128Plan depth args plan` formats [`FftPlan.c128_plan`](../sig/FFT_PLAN.md#type-c128_plan) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyrfftplan"></a>`prettyRfftPlan`

```sml
val prettyRfftPlan : int -> unit -> FftPlan.rfft_plan -> Compiler.pretty
```

`prettyRfftPlan depth args plan` formats [`FftPlan.rfft_plan`](../sig/FFT_PLAN.md#type-rfft_plan) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettynttmodulus"></a>`prettyNttModulus`

```sml
val prettyNttModulus : int -> unit -> Ntt.modulus -> Compiler.pretty
```

`prettyNttModulus depth args m` formats [`Ntt.modulus`](../sig/NTT.md#type-modulus) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettywptree"></a>`prettyWpTree`

```sml
val prettyWpTree : int -> unit -> Wavelet.wp_tree -> Compiler.pretty
```

`prettyWpTree depth args tree` formats [`Wavelet.wp_tree`](../sig/WAVELET.md#type-wp_tree) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettypartitionedconv"></a>`prettyPartitionedConv`

```sml
val prettyPartitionedConv : int -> unit -> FftConv.PartitionedConv.state -> Compiler.pretty
```

`prettyPartitionedConv depth args st` formats [`FftConv.PartitionedConv.state`](../sig/FFT_CONV.md#type-partitionedconv.state) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettystftanalyzer"></a>`prettyStftAnalyzer`

```sml
val prettyStftAnalyzer : int -> unit -> Stft.StftStream.analyzer -> Compiler.pretty
```

`prettyStftAnalyzer depth args st` formats [`Stft.StftStream.analyzer`](../sig/STFT.md#type-stftstream.analyzer) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettystftsynthesizer"></a>`prettyStftSynthesizer`

```sml
val prettyStftSynthesizer : int -> unit -> Stft.StftStream.synthesizer -> Compiler.pretty
```

`prettyStftSynthesizer depth args st` formats [`Stft.StftStream.synthesizer`](../sig/STFT.md#type-stftstream.synthesizer) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettynufftplan1d"></a>`prettyNufftPlan1d`

```sml
val prettyNufftPlan1d : int -> unit -> Nufft.plan1d -> Compiler.pretty
```

`prettyNufftPlan1d depth args plan` formats [`Nufft.plan1d`](../sig/NUFFT.md#type-plan1d) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettynufftplan2d"></a>`prettyNufftPlan2d`

```sml
val prettyNufftPlan2d : int -> unit -> Nufft.plan2d -> Compiler.pretty
```

`prettyNufftPlan2d depth args plan` formats [`Nufft.plan2d`](../sig/NUFFT.md#type-plan2d) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettynufftplan3d"></a>`prettyNufftPlan3d`

```sml
val prettyNufftPlan3d : int -> unit -> Nufft.plan3d -> Compiler.pretty
```

`prettyNufftPlan3d depth args plan` formats [`Nufft.plan3d`](../sig/NUFFT.md#type-plan3d) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettycztplan"></a>`prettyCztPlan`

```sml
val prettyCztPlan : int -> unit -> Harmonic.czt_plan -> Compiler.pretty
```

`prettyCztPlan depth args plan` formats [`Harmonic.czt_plan`](../sig/HARMONIC.md#type-czt_plan) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all eleven `lib/fft` [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/fft/fft\_repl\_sig.sml; do not edit.</sub>
