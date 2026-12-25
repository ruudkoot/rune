(* Shared bridge converting `Pretty.doc` layouts into Rune `Compiler.pretty`
   trees with exact Unicode `DisplayWidth.columns` measurement, shared by all
   library `*Repl` modules (`TensorRepl`, `SparseRepl`, `StatsRepl`, `MlRepl`,
   `NnRepl`, `FftRepl`, `AutogradRepl`, `RelRepl`, `CubeRepl`, `ChemRepl`,
   `MeshRepl`, `NlpRepl`, `UnitsRepl`, and `MathRepl`).

   Area: Text and terminals

   Equivalents: Poly/ML `PolyML.PrettyBlock` / `PolyML.addPrettyPrinter`;
   OCaml `Format` printers in `utop`. *)
signature PRETTY_REPL =
sig
  (* `textNode s` builds a `Compiler.pretty` text leaf annotated with `DisplayWidth.columns s` whenever display width differs from byte length. *)
  val textNode : string -> Compiler.pretty

  (* `docToPrettyWith {width, roleName} doc` lays out `doc` at `width` columns and converts every text piece and annotation via `roleName` into a `Compiler.pretty` tree. *)
  val docToPrettyWith : {width : int, roleName : 'role -> string} -> 'role Pretty.doc -> Compiler.pretty

  (* `unitDocToPrettyWith width doc` lays out an unstyled `unit Pretty.doc` at `width` columns into a `Compiler.pretty` tree with accurate Unicode column widths. *)
  val unitDocToPrettyWith : int -> unit Pretty.doc -> Compiler.pretty

  (* `unitDocToPretty doc` renders `doc` at default REPL width (`80` columns) into a `Compiler.pretty` tree. *)
  val unitDocToPretty : unit Pretty.doc -> Compiler.pretty

  (* `defaultWidth` is the default REPL layout column width (`80`). *)
  val defaultWidth : int
end
