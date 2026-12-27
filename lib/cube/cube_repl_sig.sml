(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Cube.t`, `CellSet.t`, `MdxAst.statement`, and `CubePlan.t`
   activated upon `rune-repl --library cube` or `:load cube`.

   Area: Databases

   Equivalents: `atoti` / `Microsoft SSAS` / `Mondrian` REPL pivot printers. *)
signature CUBE_REPL =
sig
  (* Display options controlling pivot row/col caps, cell width, borders, slicer, and telemetry. *)
  type print_options = CubeFmt.options

  (* Default print options (`CubeFmt.defaultOptions`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL cube print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` and legacy refs to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the synchronized active print options. *)
  val getPrintOptions : unit -> print_options

  (* Maximum pivot rows printed in the REPL (default `24`). Display only. *)
  val maxRows : int ref

  (* Maximum pivot columns printed in the REPL (default `12`). Display only. *)
  val maxCols : int ref

  (* Maximum cell width in terminal columns (default `28`). Display only. *)
  val maxCellWidth : int ref

  (* When `true`, render 7-bit ASCII borders instead of UTF-8 box drawing (default `false`). *)
  val ascii : bool ref

  (* When `true`, display slicer tuple banner above pivot grids (default `true`). *)
  val showSlicer : bool ref

  (* When `true`, display MOLAP/ROLAP/SQLite telemetry footer below pivot grids (default `true`). *)
  val showStats : bool ref

  (* When `true`, indent parent/child hierarchy levels on the `ROWS` axis (default `true`). *)
  val indentHierarchy : bool ref

  (* `prettyCube depth c` formats `c` as a styled `Compiler.pretty` document. *)
  val prettyCube : int -> Cube.t -> Compiler.pretty

  (* `prettyCellSet depth cs` formats `cs` as a stacked pivot-grid `Compiler.pretty` document. *)
  val prettyCellSet : int -> CellSet.t -> Compiler.pretty

  (* `prettyStmt depth stmt` formats parsed MDX statement `stmt` as a `Compiler.pretty` document. *)
  val prettyStmt : int -> MdxAst.statement -> Compiler.pretty

  (* `prettyPlan depth plan` formats physical plan `plan` as a `Compiler.pretty` document. *)
  val prettyPlan : int -> CubePlan.t -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `Cube.t`, `CellSet.t`, `MdxAst.statement`, and `CubePlan.t`. *)
  val installPrinters : unit -> unit
end
