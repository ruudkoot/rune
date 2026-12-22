(* Iterative, depth-capped parser for the Graphviz DOT language.

   Area: Data formats *)
signature DOT_PARSE =
sig
  (* `parse src` parses a DOT graph from `src` under `DotLimits.defaultLimits`.

     Supports `strict`, `graph`/`digraph`, `subgraph`, chained edges, ports and
     compass points, `"a" + "b"` string concatenation, HTML `<...>` strings,
     and C/C++/`#` comments. Iterative explicit-stack parsing guarantees safety
     against call-stack overflow on deep nesting.

     Raises: `DotError.DotError` on lexical, syntax, or limit errors.

     Example: `length (#stmts (DotParse.parse "digraph G { a -> b; }")) = 1` *)
  val parse : string -> DotAst.graph

  (* `parseWithLimits lim src` parses a DOT graph from `src` while enforcing `lim`.

     Raises: `DotError.DotError` on lexical, syntax, or limit errors. *)
  val parseWithLimits : DotLimits.limits -> string -> DotAst.graph
end
