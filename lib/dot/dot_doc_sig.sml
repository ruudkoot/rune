(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of Graphviz DOT documents.

   Untouched statements, comments (`/* */`, `//`, `#`), whitespace,
   indentation, CRLF/LF endings, identifier quoting, string concatenations,
   and attribute order re-emit verbatim (`DotDoc.toString (DotDoc.parse s) = s`).

   Area: Data formats *)
signature DOT_DOC =
sig
  (* Immutable lossless CST for a Graphviz DOT document. *)
  type doc

  (* Diff summary reporting preserved vs. rewritten bytes and nodes. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `DotLimits.defaultLimits`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `DotError.DotError` on lexical, syntax, or limit errors.

     Example: `let val s = "digraph G {\n  // keep\n  a -> b;\n}\n" in DotDoc.toString (DotDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWithLimits lim s` parses a lossless CST from `s` while enforcing `lim`.

     Raises: `DotError.DotError` on lexical, syntax, or limit errors. *)
  val parseWithLimits : DotLimits.limits -> string -> doc

  (* `fromAst g` constructs a fresh CST document from AST `g`. *)
  val fromAst : DotAst.graph -> doc

  (* ---- Projection & rendering ---- *)

  (* `toAst d` projects `d` into a `DotAst.graph`. *)
  val toAst : doc -> DotAst.graph

  (* `toString d` renders `d`, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `diffStats d` reports preserved-vs-rewritten byte and node counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* ---- Surgical minimal-diff edits ---- *)

  (* `setGraphAttr (d, name, value)` updates or inserts a top-level graph attribute
     while preserving untouched statements, comments, and formatting. *)
  val setGraphAttr : doc * DotAst.id * DotAst.id -> doc

  (* `removeGraphAttr (d, name)` removes a top-level graph attribute matching `name`. *)
  val removeGraphAttr : doc * DotAst.id -> doc

  (* `setNodeAttr (d, nodeName, name, value)` updates or inserts attribute `name=value`
     on the node statement for `nodeName`, or inserts a node statement if absent. *)
  val setNodeAttr : doc * string * DotAst.id * DotAst.id -> doc

  (* `removeNodeAttr (d, nodeName, name)` removes attribute `name` from `nodeName`'s statement. *)
  val removeNodeAttr : doc * string * DotAst.id -> doc

  (* `setEdgeAttr (d, srcName, dstName, name, value)` updates or inserts attribute
     `name=value` on the edge statement matching `(srcName, dstName)`.

     Raises: `DotError.DotError` with `DocError` if no matching edge statement exists. *)
  val setEdgeAttr : doc * string * string * DotAst.id * DotAst.id -> doc

  (* `addNode (d, nodeName, attrs)` appends a new node statement to the root graph. *)
  val addNode : doc * string * DotAst.attr list -> doc

  (* `addEdge (d, srcName, dstName, attrs)` appends a new edge statement to the root graph. *)
  val addEdge : doc * string * string * DotAst.attr list -> doc

  (* `removeNode (d, nodeName)` removes node statements for `nodeName` and edges directly
     referencing `nodeName`. *)
  val removeNode : doc * string -> doc

  (* `removeEdge (d, srcName, dstName)` removes edge statements matching `(srcName, dstName)`. *)
  val removeEdge : doc * string * string -> doc

  (* `renameNode (d, oldName, newName)` renames node identifier `oldName` to `newName`
     in place across node and edge statements while preserving attributes and comments. *)
  val renameNode : doc * string * string -> doc

  (* `setSubgraphAttr (d, subgraphName, name, value)` updates or inserts a graph
     attribute inside the named subgraph `subgraphName`.

     Raises: `DotError.DotError` with `DocError` if `subgraphName` is not found. *)
  val setSubgraphAttr : doc * string * DotAst.id * DotAst.id -> doc
end
