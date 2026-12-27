# signature BIO_REPL

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_repl\_sig.sml](../../../../lib/bio/bio_repl_sig.sml) |

## Synopsis

```sml
signature BIO_REPL
structure BioRepl :> BIO_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioRepl`](../str/BioRepl.md) | REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core `lib/bio` opaque types. | [lib/bio/bio\_repl.sml](../../../../lib/bio/bio_repl.sml) |

REPL display options and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for core
`lib/bio` opaque types (`BioCoord.{pos, span, region}`,
`BioSeq.{seq, dna2bit, qual, genetic_code}`, [`BioInterval.index`](../sig/BIO_INTERVAL.md#type-index),
[`BioMsa.msa`](../sig/BIO_MSA.md#type-msa), [`BioAlign.subst_matrix`](../sig/BIO_ALIGN.md#type-subst_matrix),
`BioFmIndex.{fm_index, minimizer_index, pwm}`, [`BioHmm.profile`](../sig/BIO_HMM.md#type-profile),
`BioPhylo.{lca_index, node}`, and [`BioPileup.engine`](../sig/BIO_PILEUP.md#type-engine)).

When `lib/bio` is loaded in `rune-repl`, [`BioRepl`](../str/BioRepl.md) automatically installs
custom pretty-printers. In batch programs compiled by `rune`, printer
registration is a zero-cost no-op.

**Equivalents** Biopython `Bio.Seq.Seq` / `Bio.Align.MultipleSeqAlignment`
`__repr__` formatters; Poly/ML `PolyML.addPrettyPrinter`.

## Interface

<pre>
signature BIO_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.ascii">ascii</a> : bool,
    <a href="#fld-print_options.maxseqpreview">maxSeqPreview</a> : int,
    <a href="#fld-print_options.maxitems">maxItems</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-prettypos">prettyPos</a> : int -&gt; unit -&gt; BioCoord.pos -&gt; Compiler.pretty
  val <a href="#val-prettyspan">prettySpan</a> : int -&gt; unit -&gt; BioCoord.span -&gt; Compiler.pretty
  val <a href="#val-prettyregion">prettyRegion</a> : int -&gt; unit -&gt; BioCoord.region -&gt; Compiler.pretty
  val <a href="#val-prettyseq">prettySeq</a> : int -&gt; unit -&gt; BioSeq.seq -&gt; Compiler.pretty
  val <a href="#val-prettydna2bit">prettyDna2Bit</a> : int -&gt; unit -&gt; BioSeq.dna2bit -&gt; Compiler.pretty
  val <a href="#val-prettyqual">prettyQual</a> : int -&gt; unit -&gt; BioSeq.qual -&gt; Compiler.pretty
  val <a href="#val-prettygeneticcode">prettyGeneticCode</a> : int -&gt; unit -&gt; BioSeq.genetic_code -&gt; Compiler.pretty
  val <a href="#val-prettyintervalindex">prettyIntervalIndex</a> : int -&gt; ('a * int -&gt; Compiler.pretty) -&gt; 'a BioInterval.index -&gt; Compiler.pretty
  val <a href="#val-prettymsa">prettyMsa</a> : int -&gt; unit -&gt; BioMsa.msa -&gt; Compiler.pretty
  val <a href="#val-prettysubstmatrix">prettySubstMatrix</a> : int -&gt; unit -&gt; BioAlign.subst_matrix -&gt; Compiler.pretty
  val <a href="#val-prettyfmindex">prettyFmIndex</a> : int -&gt; unit -&gt; BioFmIndex.fm_index -&gt; Compiler.pretty
  val <a href="#val-prettyminimizerindex">prettyMinimizerIndex</a> : int -&gt; unit -&gt; BioFmIndex.minimizer_index -&gt; Compiler.pretty
  val <a href="#val-prettypwm">prettyPwm</a> : int -&gt; unit -&gt; BioFmIndex.pwm -&gt; Compiler.pretty
  val <a href="#val-prettyhmmprofile">prettyHmmProfile</a> : int -&gt; unit -&gt; BioHmm.profile -&gt; Compiler.pretty
  val <a href="#val-prettyphylolca">prettyPhyloLca</a> : int -&gt; unit -&gt; BioPhylo.lca_index -&gt; Compiler.pretty
  val <a href="#val-prettyphylonode">prettyPhyloNode</a> : int -&gt; unit -&gt; BioPhylo.node -&gt; Compiler.pretty
  val <a href="#val-prettypileupengine">prettyPileupEngine</a> : int -&gt; unit -&gt; BioPileup.engine -&gt; Compiler.pretty
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  ascii : bool,
  maxSeqPreview : int,
  maxItems : int
}
```

Display options governing `lib/bio` REPL pretty-printers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` | Render 7-bit ASCII separators instead of UTF-8 middle dots (default `false`). |
| <a name="fld-print_options.maxseqpreview"></a>`maxSeqPreview` | `int` | Maximum sequence characters displayed in inline previews (default `32`). |
| <a name="fld-print_options.maxitems"></a>`maxItems` | `int` | Maximum chromosome or list items displayed in summaries (default `12`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default REPL print options (`ascii = false`, `maxSeqPreview = 32`, `maxItems = 12`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL display options for `lib/bio`.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current `!replOptions`.

### <a name="val-prettypos"></a>`prettyPos`

```sml
val prettyPos : int -> unit -> BioCoord.pos -> Compiler.pretty
```

`prettyPos depth args p` formats [`BioCoord.pos`](../sig/BIO_COORD.md#type-pos) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyspan"></a>`prettySpan`

```sml
val prettySpan : int -> unit -> BioCoord.span -> Compiler.pretty
```

`prettySpan depth args sp` formats [`BioCoord.span`](../sig/BIO_COORD.md#type-span) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyregion"></a>`prettyRegion`

```sml
val prettyRegion : int -> unit -> BioCoord.region -> Compiler.pretty
```

`prettyRegion depth args r` formats [`BioCoord.region`](../sig/BIO_COORD.md#type-region) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyseq"></a>`prettySeq`

```sml
val prettySeq : int -> unit -> BioSeq.seq -> Compiler.pretty
```

`prettySeq depth args s` formats [`BioSeq.seq`](../sig/BIO_SEQ.md#type-seq) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettydna2bit"></a>`prettyDna2Bit`

```sml
val prettyDna2Bit : int -> unit -> BioSeq.dna2bit -> Compiler.pretty
```

`prettyDna2Bit depth args d` formats [`BioSeq.dna2bit`](../sig/BIO_SEQ.md#type-dna2bit) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyqual"></a>`prettyQual`

```sml
val prettyQual : int -> unit -> BioSeq.qual -> Compiler.pretty
```

`prettyQual depth args q` formats [`BioSeq.qual`](../sig/BIO_SEQ.md#type-qual) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettygeneticcode"></a>`prettyGeneticCode`

```sml
val prettyGeneticCode : int -> unit -> BioSeq.genetic_code -> Compiler.pretty
```

`prettyGeneticCode depth args gc` formats [`BioSeq.genetic_code`](../sig/BIO_SEQ.md#type-genetic_code) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyintervalindex"></a>`prettyIntervalIndex`

```sml
val prettyIntervalIndex : int -> ('a * int -> Compiler.pretty) -> 'a BioInterval.index -> Compiler.pretty
```

`prettyIntervalIndex depth showElem idx` formats `'a BioInterval.index` for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettymsa"></a>`prettyMsa`

```sml
val prettyMsa : int -> unit -> BioMsa.msa -> Compiler.pretty
```

`prettyMsa depth args m` formats [`BioMsa.msa`](../sig/BIO_MSA.md#type-msa) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettysubstmatrix"></a>`prettySubstMatrix`

```sml
val prettySubstMatrix : int -> unit -> BioAlign.subst_matrix -> Compiler.pretty
```

`prettySubstMatrix depth args mat` formats [`BioAlign.subst_matrix`](../sig/BIO_ALIGN.md#type-subst_matrix) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyfmindex"></a>`prettyFmIndex`

```sml
val prettyFmIndex : int -> unit -> BioFmIndex.fm_index -> Compiler.pretty
```

`prettyFmIndex depth args idx` formats [`BioFmIndex.fm_index`](../sig/BIO_FM_INDEX.md#type-fm_index) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyminimizerindex"></a>`prettyMinimizerIndex`

```sml
val prettyMinimizerIndex : int -> unit -> BioFmIndex.minimizer_index -> Compiler.pretty
```

`prettyMinimizerIndex depth args idx` formats [`BioFmIndex.minimizer_index`](../sig/BIO_FM_INDEX.md#type-minimizer_index) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettypwm"></a>`prettyPwm`

```sml
val prettyPwm : int -> unit -> BioFmIndex.pwm -> Compiler.pretty
```

`prettyPwm depth args p` formats [`BioFmIndex.pwm`](../sig/BIO_FM_INDEX.md#type-pwm) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyhmmprofile"></a>`prettyHmmProfile`

```sml
val prettyHmmProfile : int -> unit -> BioHmm.profile -> Compiler.pretty
```

`prettyHmmProfile depth args p` formats [`BioHmm.profile`](../sig/BIO_HMM.md#type-profile) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyphylolca"></a>`prettyPhyloLca`

```sml
val prettyPhyloLca : int -> unit -> BioPhylo.lca_index -> Compiler.pretty
```

`prettyPhyloLca depth args idx` formats [`BioPhylo.lca_index`](../sig/BIO_PHYLO.md#type-lca_index) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettyphylonode"></a>`prettyPhyloNode`

```sml
val prettyPhyloNode : int -> unit -> BioPhylo.node -> Compiler.pretty
```

`prettyPhyloNode depth args nd` formats [`BioPhylo.node`](../sig/BIO_PHYLO.md#type-node) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-prettypileupengine"></a>`prettyPileupEngine`

```sml
val prettyPileupEngine : int -> unit -> BioPileup.engine -> Compiler.pretty
```

`prettyPileupEngine depth args eng` formats [`BioPileup.engine`](../sig/BIO_PILEUP.md#type-engine) for [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter).

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers all seventeen [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks.

---

<sub>Generated by runedoc from lib/bio/bio\_repl\_sig.sml; do not edit.</sub>
