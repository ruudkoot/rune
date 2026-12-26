(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for core
   `lib/bio` opaque types (`BioCoord.{pos, span, region}`,
   `BioSeq.{seq, dna2bit, qual, genetic_code}`, `BioInterval.index`,
   `BioMsa.msa`, `BioAlign.subst_matrix`,
   `BioFmIndex.{fm_index, minimizer_index, pwm}`, `BioHmm.profile`,
   `BioPhylo.{lca_index, node}`, and `BioPileup.engine`).

   When `lib/bio` is loaded in `rune-repl`, `BioRepl` automatically installs
   custom pretty-printers. In batch programs compiled by `rune`, printer
   registration is a zero-cost no-op.

   Area: Science and engineering

   Equivalents: Biopython `Bio.Seq.Seq` / `Bio.Align.MultipleSeqAlignment`
   `__repr__` formatters; Poly/ML `PolyML.addPrettyPrinter`. *)
signature BIO_REPL =
sig
  (* Display options governing `lib/bio` REPL pretty-printers. *)
  type print_options = {
    ascii : bool,         (* Render 7-bit ASCII separators instead of UTF-8 middle dots (default `false`). *)
    maxSeqPreview : int,  (* Maximum sequence characters displayed in inline previews (default `32`). *)
    maxItems : int        (* Maximum chromosome or list items displayed in summaries (default `12`). *)
  }

  (* Default REPL print options (`ascii = false`, `maxSeqPreview = 32`, `maxItems = 12`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL display options for `lib/bio`. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyPos depth args p` formats `BioCoord.pos` for `Compiler.addPrettyPrinter`. *)
  val prettyPos : int -> unit -> BioCoord.pos -> Compiler.pretty

  (* `prettySpan depth args sp` formats `BioCoord.span` for `Compiler.addPrettyPrinter`. *)
  val prettySpan : int -> unit -> BioCoord.span -> Compiler.pretty

  (* `prettyRegion depth args r` formats `BioCoord.region` for `Compiler.addPrettyPrinter`. *)
  val prettyRegion : int -> unit -> BioCoord.region -> Compiler.pretty

  (* `prettySeq depth args s` formats `BioSeq.seq` for `Compiler.addPrettyPrinter`. *)
  val prettySeq : int -> unit -> BioSeq.seq -> Compiler.pretty

  (* `prettyDna2Bit depth args d` formats `BioSeq.dna2bit` for `Compiler.addPrettyPrinter`. *)
  val prettyDna2Bit : int -> unit -> BioSeq.dna2bit -> Compiler.pretty

  (* `prettyQual depth args q` formats `BioSeq.qual` for `Compiler.addPrettyPrinter`. *)
  val prettyQual : int -> unit -> BioSeq.qual -> Compiler.pretty

  (* `prettyGeneticCode depth args gc` formats `BioSeq.genetic_code` for `Compiler.addPrettyPrinter`. *)
  val prettyGeneticCode : int -> unit -> BioSeq.genetic_code -> Compiler.pretty

  (* `prettyIntervalIndex depth showElem idx` formats `'a BioInterval.index` for `Compiler.addPrettyPrinter`. *)
  val prettyIntervalIndex : int -> ('a * int -> Compiler.pretty) -> 'a BioInterval.index -> Compiler.pretty

  (* `prettyMsa depth args m` formats `BioMsa.msa` for `Compiler.addPrettyPrinter`. *)
  val prettyMsa : int -> unit -> BioMsa.msa -> Compiler.pretty

  (* `prettySubstMatrix depth args mat` formats `BioAlign.subst_matrix` for `Compiler.addPrettyPrinter`. *)
  val prettySubstMatrix : int -> unit -> BioAlign.subst_matrix -> Compiler.pretty

  (* `prettyFmIndex depth args idx` formats `BioFmIndex.fm_index` for `Compiler.addPrettyPrinter`. *)
  val prettyFmIndex : int -> unit -> BioFmIndex.fm_index -> Compiler.pretty

  (* `prettyMinimizerIndex depth args idx` formats `BioFmIndex.minimizer_index` for `Compiler.addPrettyPrinter`. *)
  val prettyMinimizerIndex : int -> unit -> BioFmIndex.minimizer_index -> Compiler.pretty

  (* `prettyPwm depth args p` formats `BioFmIndex.pwm` for `Compiler.addPrettyPrinter`. *)
  val prettyPwm : int -> unit -> BioFmIndex.pwm -> Compiler.pretty

  (* `prettyHmmProfile depth args p` formats `BioHmm.profile` for `Compiler.addPrettyPrinter`. *)
  val prettyHmmProfile : int -> unit -> BioHmm.profile -> Compiler.pretty

  (* `prettyPhyloLca depth args idx` formats `BioPhylo.lca_index` for `Compiler.addPrettyPrinter`. *)
  val prettyPhyloLca : int -> unit -> BioPhylo.lca_index -> Compiler.pretty

  (* `prettyPhyloNode depth args nd` formats `BioPhylo.node` for `Compiler.addPrettyPrinter`. *)
  val prettyPhyloNode : int -> unit -> BioPhylo.node -> Compiler.pretty

  (* `prettyPileupEngine depth args eng` formats `BioPileup.engine` for `Compiler.addPrettyPrinter`. *)
  val prettyPileupEngine : int -> unit -> BioPileup.engine -> Compiler.pretty

  (* `installPrinters ()` registers all seventeen `Compiler.addPrettyPrinter` hooks. *)
  val installPrinters : unit -> unit
end
