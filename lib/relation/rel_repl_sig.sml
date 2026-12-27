(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Rel.t`, `Rel.ordered`, and `RelOltp.t` activated upon
   `rune-repl --library relation` or `:load relation`.

   Area: Databases

   Equivalents: `pandas` `DataFrame.__repr__`; `Polars` / `DuckDB` REPL table printers. *)
signature REL_REPL =
sig
  (* Display options controlling row/column limits, cell truncation, ASCII borders, types, and FDs. *)
  type print_options = RelFmt.options

  (* Default print options (`RelFmt.defaultOptions`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL relation print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` and legacy refs to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the synchronized active print options. *)
  val getPrintOptions : unit -> print_options

  (* Maximum rows printed by REPL table printers (default `20`). Display only. *)
  val maxRows : int ref

  (* Maximum columns printed by REPL table printers (default `12`). Display only. *)
  val maxCols : int ref

  (* Maximum cell width in terminal columns (default `32`). Display only. *)
  val maxCellWidth : int ref

  (* When `true`, render 7-bit ASCII borders instead of UTF-8 box drawing (default `false`). *)
  val ascii : bool ref

  (* When `true`, display column storage types under headers (default `true`). *)
  val showTypes : bool ref

  (* When `true`, display synthesized candidate keys and FDs in the table banner (default `true`). *)
  val showFds : bool ref

  (* `prettyRel depth r` formats `r` as a styled `Compiler.pretty` document reading the display refs above. *)
  val prettyRel : int -> Rel.t -> Compiler.pretty

  (* `prettyOrdered depth ord` formats `ord` as a styled `Compiler.pretty` document. *)
  val prettyOrdered : int -> Rel.ordered -> Compiler.pretty

  (* `textNode s` builds a `Compiler.pretty` text leaf annotated with `DisplayWidth.columns s` when UTF-8 display width differs from byte length. *)
  val textNode : string -> Compiler.pretty

  (* `docToPrettyWith roleName doc` renders a `role Pretty.doc` into a styled `Compiler.pretty` tree using `roleName`. *)
  val docToPrettyWith : ('role -> string) -> 'role Pretty.doc -> Compiler.pretty

  (* `unitDocToPretty doc` renders an unstyled `unit Pretty.doc` into a `Compiler.pretty` tree. *)
  val unitDocToPretty : unit Pretty.doc -> Compiler.pretty

  (* `prettyOltp depth tbl` formats `tbl` as a styled `Compiler.pretty` document. *)
  val prettyOltp : int -> RelOltp.t -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `Rel.t`, `Rel.ordered`, and `RelOltp.t`. *)
  val installPrinters : unit -> unit
end
