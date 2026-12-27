# signature CHEM_REPL

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_repl\_sig.sml](../../../../lib/chem/io/chem_repl_sig.sml) |

## Synopsis

```sml
signature CHEM_REPL
structure ChemRepl :> CHEM_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemRepl`](../str/ChemRepl.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for `ChemMol.t`, `ChemReaction.reaction`, [`ChemBio.structure_bio`](../sig/CHEM_BIO.md#type-structure_bio), `ChemCrystal.crystal`, and [`ChemQuantumIo.qc_result`](../sig/CHEM_QUANTUM_IO.md#type-qc_result). | [lib/chem/io/chem\_repl.sml](../../../../lib/chem/io/chem_repl.sml) |

Display-only REPL configuration and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter)
hooks for [`ChemMol.t`](../../chem/sig/CHEM_MOL.md#type-t), [`ChemReaction.reaction`](../../chem/sig/CHEM_REACTION.md#type-reaction), [`ChemBio.structure_bio`](../sig/CHEM_BIO.md#type-structure_bio),
[`ChemCrystal.crystal`](../../chem/sig/CHEM_CRYSTAL.md#type-crystal), and [`ChemQuantumIo.qc_result`](../sig/CHEM_QUANTUM_IO.md#type-qc_result) activated upon
`rune-repl --library chem/io` or `:load chem/io`.

**Equivalents** RDKit `Chem.Draw` / IPython `_repr_svg_` display hooks;
Poly/ML `PolyML.addPrettyPrinter`.

## Interface

<pre>
signature CHEM_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.maxatoms">maxAtoms</a> : int,
    <a href="#fld-print_options.ascii">ascii</a> : bool,
    <a href="#fld-print_options.showformula">showFormula</a> : bool,
    <a href="#fld-print_options.showproperties">showProperties</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-maxatoms">maxAtoms</a> : int ref
  val <a href="#val-ascii">ascii</a> : bool ref
  val <a href="#val-showformula">showFormula</a> : bool ref
  val <a href="#val-showproperties">showProperties</a> : bool ref
  val <a href="#val-prettymol">prettyMol</a> : ChemMol.t -&gt; unit Pretty.doc
  val <a href="#val-prettyreaction">prettyReaction</a> : ChemReaction.reaction -&gt; unit Pretty.doc
  val <a href="#val-prettybio">prettyBio</a> : ChemBio.structure_bio -&gt; unit Pretty.doc
  val <a href="#val-prettycrystal">prettyCrystal</a> : ChemCrystal.crystal -&gt; unit Pretty.doc
  val <a href="#val-prettyqc">prettyQc</a> : ChemQuantumIo.qc_result -&gt; unit Pretty.doc
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  maxAtoms : int,
  ascii : bool,
  showFormula : bool,
  showProperties : bool
}
```

Canonical REPL display options for `lib/chem/io` pretty-printers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.maxatoms"></a>`maxAtoms` | `int` | Maximum atoms or crystal sites displayed in REPL pretty output (default `24`). |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` | When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (default `false`). |
| <a name="fld-print_options.showformula"></a>`showFormula` | `bool` | When `true`, display molecular formulas and molecular weights in REPL summaries (default `true`). |
| <a name="fld-print_options.showproperties"></a>`showProperties` | `bool` | When `true`, display molecule metadata properties and descriptor summaries (default `true`). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default REPL print options (`maxAtoms = 24`, `ascii = false`, `showFormula = true`, `showProperties = true`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL display options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) and the synchronized toggle refs to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the current synchronized REPL print options.

### <a name="val-maxatoms"></a>`maxAtoms`

```sml
val maxAtoms : int ref
```

Maximum atoms or crystal sites displayed in REPL pretty output (default `24`).

### <a name="val-ascii"></a>`ascii`

```sml
val ascii : bool ref
```

When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (default `false`).

### <a name="val-showformula"></a>`showFormula`

```sml
val showFormula : bool ref
```

When `true`, display molecular formulas and molecular weights in REPL molecule summaries (default `true`).

### <a name="val-showproperties"></a>`showProperties`

```sml
val showProperties : bool ref
```

When `true`, display molecule metadata properties and descriptor summaries in REPL molecule output (default `true`).

### <a name="val-prettymol"></a>`prettyMol`

```sml
val prettyMol : ChemMol.t -> unit Pretty.doc
```

`prettyMol mol` formats `mol` as a `unit Pretty.doc` using the current REPL display options.

**Example** `String.isSubstring "C2H6O" (Pretty.render 80 (prettyMol (ChemSmiles.parse "CCO")))`

### <a name="val-prettyreaction"></a>`prettyReaction`

```sml
val prettyReaction : ChemReaction.reaction -> unit Pretty.doc
```

`prettyReaction rxn` formats `rxn` as a `unit Pretty.doc` using the current [`ascii`](#val-ascii) and [`maxAtoms`](#val-maxatoms) options.

**Example** `String.isSubstring "Reaction" (Pretty.render 80 (prettyReaction (ChemReactionIo.parseSmirks "C.O>>CO")))`

### <a name="val-prettybio"></a>`prettyBio`

```sml
val prettyBio : ChemBio.structure_bio -> unit Pretty.doc
```

`prettyBio st` formats macromolecular structure `st` as a `unit Pretty.doc`.

**Example** `String.isSubstring "Structure" (Pretty.render 80 (prettyBio (ChemBio.parsePdb "HEADER    DEMO\nEND\n")))`

### <a name="val-prettycrystal"></a>`prettyCrystal`

```sml
val prettyCrystal : ChemCrystal.crystal -> unit Pretty.doc
```

`prettyCrystal cryst` formats periodic crystal `cryst` as a `unit Pretty.doc` using the current [`ascii`](#val-ascii) and [`maxAtoms`](#val-maxatoms) options.

**Example** `String.isSubstring "Crystal" (Pretty.render 80 (prettyCrystal (ChemCrystalIo.parsePoscar "Cu\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\nCu\n1\nDirect\n0 0 0\n")))`

### <a name="val-prettyqc"></a>`prettyQc`

```sml
val prettyQc : ChemQuantumIo.qc_result -> unit Pretty.doc
```

`prettyQc qc` formats quantum chemistry summary `qc` as a `unit Pretty.doc` using the current [`ascii`](#val-ascii) option.

**Example** `String.isSubstring "ORCA" (Pretty.render 80 (prettyQc (ChemQuantumIo.parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.0\nORCA TERMINATED NORMALLY\n")))`

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for chemistry types.

Installs printers for [`ChemMol.t`](../../chem/sig/CHEM_MOL.md#type-t), [`ChemReaction.reaction`](../../chem/sig/CHEM_REACTION.md#type-reaction), [`ChemBio.structure_bio`](../sig/CHEM_BIO.md#type-structure_bio),
[`ChemCrystal.crystal`](../../chem/sig/CHEM_CRYSTAL.md#type-crystal), and [`ChemQuantumIo.qc_result`](../sig/CHEM_QUANTUM_IO.md#type-qc_result).
In batch programs compiled by `rune` without a REPL, this is a zero-cost no-op.

**Example** `(installPrinters (); true)`

## See also

[`CHEM_FORMAT`](../sig/CHEM_FORMAT.md), `CHEM_MOL`, `CHEM_REACTION`, [`CHEM_REACTION_IO`](../sig/CHEM_REACTION_IO.md),
[`CHEM_BIO`](../sig/CHEM_BIO.md), `CHEM_CRYSTAL`, [`CHEM_CRYSTAL_IO`](../sig/CHEM_CRYSTAL_IO.md), [`CHEM_QUANTUM_IO`](../sig/CHEM_QUANTUM_IO.md),
`PrettyRepl`, `Pretty`, `Compiler`

---

<sub>Generated by runedoc from lib/chem/io/chem\_repl\_sig.sml; do not edit.</sub>
