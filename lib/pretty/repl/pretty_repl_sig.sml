(* Bridge converting `Pretty.doc` layouts into `Compiler.pretty` trees
   with Unicode `DisplayWidth.columns` measurement.

   Shared by library `*Repl` modules (`TensorRepl`, `SparseRepl`, `StatsRepl`,
   `MlRepl`, `NnRepl`, `FftRepl`, `AutogradRepl`, `RelRepl`, `CubeRepl`,
   `ChemRepl`, `MeshRepl`, `NlpRepl`, `UnitsRepl`, and `MathRepl`).

   Area: Text and terminals

   Equivalents: Poly/ML `PolyML.PrettyBlock` / `PolyML.addPrettyPrinter`;
   OCaml `Format` printers in `utop`. *)
signature PRETTY_REPL =
sig
  (* `textNode s` builds a `Compiler.pretty` text leaf annotated with
     `DisplayWidth.columns s` whenever display width differs from byte length. *)
  val textNode : string -> Compiler.pretty

  (* `docToPrettyWith {width, roleName} doc` lays out `doc` at `width` columns
     and converts text and role annotations into a `Compiler.pretty` tree.

     Non-positive `width` values are clamped to `0`, and empty role blocks
     are omitted. *)
  val docToPrettyWith : {width : int, roleName : 'role -> string} -> 'role Pretty.doc -> Compiler.pretty

  (* `unitDocToPrettyWith width doc` lays out an unstyled `unit Pretty.doc` at
     `width` columns into a `Compiler.pretty` tree with Unicode column widths.

     Non-positive `width` values are clamped to `0`. *)
  val unitDocToPrettyWith : int -> unit Pretty.doc -> Compiler.pretty

  (* `unitDocToPretty doc` renders `doc` at default REPL width (`80` columns)
     into a `Compiler.pretty` tree. *)
  val unitDocToPretty : unit Pretty.doc -> Compiler.pretty

  (* `defaultWidth` is the default REPL layout column width (`80`). *)
  val defaultWidth : int
end
