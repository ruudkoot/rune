(* Canonical, operator-aware, and AST dump printers for Prolog terms.

   `showCanonical` implements ISO `write_canonical/1` (all atoms quoted when
   required, operators ignored, canonical `.`/`[]` lists). `showTerm`
   implements ISO `write_term/2,3` with minimal parenthesization respecting
   operator priorities and associativity while preventing lexical token gluing.

   Area: Compiler and languages *)
signature PL_PRINT =
sig
  (* Formatting options corresponding to ISO `write_term/3` options. *)
  type options = {
    quoted : bool,
    ignoreOps : bool,
    numbervars : bool,
    maxDepth : int option,
    opTable : PlOp.table
  }

  (* Default ISO `write/1` options: unquoted, operators active, no `numbervars`,
     unbounded depth, and `PlOp.iso`. *)
  val defaultOptions : options

  (* ISO `writeq/1` options: quoted atoms, operators active, and `PlOp.iso`. *)
  val quotedOptions : options

  (* ISO `write_canonical/1` options: quoted atoms and `ignoreOps = true`. *)
  val canonicalOptions : options

  (* `needsQuoting name` is `true` when atom `name` must be single-quoted to
     read back as an atom under ISO/IEC 13211-1 lexical rules. *)
  val needsQuoting : string -> bool

  (* `quoteAtom name` wraps `name` in single quotes with ISO and WD TS 13211-4
     escape sequences for quotes, backslashes, and control characters. *)
  val quoteAtom : string -> string

  (* `showCanonical term` prints `term` in ISO canonical syntax (`write_canonical`). *)
  val showCanonical : PlAst.term -> string

  (* `showTerm opts term` prints `term` according to `opts`, inserting minimal
     parentheses and spacing so quoted output round-trips through `PlParser`. *)
  val showTerm : options -> PlAst.term -> string

  (* `showItem opts item` prints a top-level directive or clause terminated by
     a full stop `.`, inserting a separating space before `.` when needed. *)
  val showItem : options -> PlAst.program_item -> string

  (* `showAst term` formats the structural AST representation of `term` for
     `--dump-ast` diagnostics. *)
  val showAst : PlAst.term -> string

  (* `showItemAst item` formats the structural AST representation of a
     directive or clause for `--dump-ast` diagnostics. *)
  val showItemAst : PlAst.program_item -> string
end
