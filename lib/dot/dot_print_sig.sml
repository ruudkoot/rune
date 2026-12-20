(* Pretty-printer and compact formatter for Graphviz `DotAst.graph` values.

   Area: Data formats *)
signature DOT_PRINT =
sig
  (* Formatting options controlling indentation, target line width, and compactness. *)
  type options = {
    indent : int,
    width : int,
    compact : bool
  }

  (* Default pretty-printing options (`indent = 2`, `width = 100`, `compact = false`). *)
  val defaultOptions : options

  (* Single-line compact printing options (`indent = 0`, `compact = true`). *)
  val compactOptions : options

  (* `escapeText s` escapes all `\`, `"`, `\n`, `\r`, and `\t` in plain text `s`
     for embedding inside a DOT double-quoted string.

     Example: `DotPrint.escapeText "a\"b\nc" = "a\\\"b\\nc"` *)
  val escapeText : string -> string

  (* `quotedText s` constructs `DotAst.Quoted (escapeText s)`.

     Example: `DotAst.idValue (DotPrint.quotedText "hi") = "hi"` *)
  val quotedText : string -> DotAst.id

  (* `formatId id` formats a `DotAst.id` into valid DOT token text, quoting
     unquoted `Ident` strings if they contain special characters or keywords.

     Example: `DotPrint.formatId (DotAst.Ident "node") = "\"node\""` *)
  val formatId : DotAst.id -> string

  (* `toPretty opts g` builds a `Pretty.doc` representing graph `g` under `opts`. *)
  val toPretty : options -> DotAst.graph -> unit Pretty.doc

  (* `toStringWith opts g` renders `g` to a string using `opts`. *)
  val toStringWith : options -> DotAst.graph -> string

  (* `toString g` renders `g` with `defaultOptions`.

     Example: `String.isSubstring "digraph G" (DotPrint.toString {strict = false, kind = DotAst.DigraphKind, id = SOME (DotAst.Ident "G"), stmts = []})` *)
  val toString : DotAst.graph -> string

  (* `toCompactString g` renders `g` in single-line compact form.

     Example: `DotPrint.toCompactString (DotAst.emptyGraph DotAst.DigraphKind) = "digraph {}"` *)
  val toCompactString : DotAst.graph -> string
end
