(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `ChemMol.t`, `ChemReaction.reaction`, `ChemBio.structure_bio`,
   `ChemCrystal.crystal`, and `ChemQuantumIo.qc_result` activated upon
   `rune-repl --library chem/io` or `:load chem/io`.

   Area: Science and engineering

   Equivalents: RDKit `Chem.Draw` / IPython `_repr_svg_` display hooks;
   Poly/ML `PolyML.addPrettyPrinter`.

   See also: `CHEM_FORMAT`, `CHEM_MOL`, `CHEM_REACTION`, `CHEM_REACTION_IO`,
   `CHEM_BIO`, `CHEM_CRYSTAL`, `CHEM_CRYSTAL_IO`, `CHEM_QUANTUM_IO`,
   `PrettyRepl`, `Pretty`, `Compiler` *)
signature CHEM_REPL =
sig
  (* Canonical REPL display options for `lib/chem/io` pretty-printers. *)
  type print_options = {
    maxAtoms : int,       (* Maximum atoms or crystal sites displayed in REPL pretty output (default `24`). *)
    ascii : bool,         (* When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (default `false`). *)
    showFormula : bool,   (* When `true`, display molecular formulas and molecular weights in REPL summaries (default `true`). *)
    showProperties : bool (* When `true`, display molecule metadata properties and descriptor summaries (default `true`). *)
  }

  (* Default REPL print options (`maxAtoms = 24`, `ascii = false`, `showFormula = true`, `showProperties = true`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL display options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` and the synchronized toggle refs to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current synchronized REPL print options. *)
  val getPrintOptions : unit -> print_options

  (* Maximum atoms or crystal sites displayed in REPL pretty output (default `24`). *)
  val maxAtoms : int ref

  (* When `true`, render 7-bit ASCII formatting instead of UTF-8 symbols (default `false`). *)
  val ascii : bool ref

  (* When `true`, display molecular formulas and molecular weights in REPL molecule summaries (default `true`). *)
  val showFormula : bool ref

  (* When `true`, display molecule metadata properties and descriptor summaries in REPL molecule output (default `true`). *)
  val showProperties : bool ref

  (* `prettyMol mol` formats `mol` as a `unit Pretty.doc` using the current REPL display options.

     Example: `String.isSubstring "C2H6O" (Pretty.render 80 (prettyMol (ChemSmiles.parse "CCO")))` *)
  val prettyMol : ChemMol.t -> unit Pretty.doc

  (* `prettyReaction rxn` formats `rxn` as a `unit Pretty.doc` using the current `ascii` and `maxAtoms` options.

     Example: `String.isSubstring "Reaction" (Pretty.render 80 (prettyReaction (ChemReactionIo.parseSmirks "C.O>>CO")))` *)
  val prettyReaction : ChemReaction.reaction -> unit Pretty.doc

  (* `prettyBio st` formats macromolecular structure `st` as a `unit Pretty.doc`.

     Example: `String.isSubstring "Structure" (Pretty.render 80 (prettyBio (ChemBio.parsePdb "HEADER    DEMO\nEND\n")))` *)
  val prettyBio : ChemBio.structure_bio -> unit Pretty.doc

  (* `prettyCrystal cryst` formats periodic crystal `cryst` as a `unit Pretty.doc` using the current `ascii` and `maxAtoms` options.

     Example: `String.isSubstring "Crystal" (Pretty.render 80 (prettyCrystal (ChemCrystalIo.parsePoscar "Cu\n1.0\n3.6 0 0\n0 3.6 0\n0 0 3.6\nCu\n1\nDirect\n0 0 0\n")))` *)
  val prettyCrystal : ChemCrystal.crystal -> unit Pretty.doc

  (* `prettyQc qc` formats quantum chemistry summary `qc` as a `unit Pretty.doc` using the current `ascii` option.

     Example: `String.isSubstring "ORCA" (Pretty.render 80 (prettyQc (ChemQuantumIo.parseOrcaLog "O   R   C   A\nFINAL SINGLE POINT ENERGY     -1.0\nORCA TERMINATED NORMALLY\n")))` *)
  val prettyQc : ChemQuantumIo.qc_result -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for chemistry types.

     Installs printers for `ChemMol.t`, `ChemReaction.reaction`, `ChemBio.structure_bio`,
     `ChemCrystal.crystal`, and `ChemQuantumIo.qc_result`.
     In batch programs compiled by `rune` without a REPL, this is a zero-cost no-op.

     Example: `(installPrinters (); true)` *)
  val installPrinters : unit -> unit
end
