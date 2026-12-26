(* REPL display options and automatic `Compiler.addPrettyPrinter` hooks for
   `('n, 'e) Graph.t` and `GraphCsr.t`.

   When `lib/graph` is loaded in `rune-repl`, `GraphRepl` automatically installs
   custom pretty-printers directly over `Compiler.addPrettyPrinter` without
   requiring `lib/pretty`. In batch programs compiled by `rune`, printer
   registration is a zero-cost no-op.

   Area: Mathematics, time, and finance

   Equivalents: `NetworkX` `G.__str__` / `nx.info`; `igraph` `summary()`;
   `Boost.Graph` `print_graph`. *)
signature GRAPH_REPL =
sig
  (* Formatting options controlling node/edge preview counts, degree display, and numeric precision. *)
  type print_options = {
    maxNodes : int,
    maxEdges : int,
    showDegrees : bool,
    showWeights : bool,
    precision : int
  }

  (* Default print options (`maxNodes = 8`, `maxEdges = 12`, `showDegrees = true`, `showWeights = true`, `precision = 4`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL graph print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the current `!replOptions`. *)
  val getPrintOptions : unit -> print_options

  (* `prettyGraph depth (showNode, showEdge) g` formats `('n, 'e) Graph.t` for `Compiler.addPrettyPrinter`. *)
  val prettyGraph : int -> ('n * int -> Compiler.pretty) * ('e * int -> Compiler.pretty) -> ('n, 'e) Graph.t -> Compiler.pretty

  (* `prettyCsr depth args csr` formats `GraphCsr.t` for `Compiler.addPrettyPrinter`. *)
  val prettyCsr : int -> unit -> GraphCsr.t -> Compiler.pretty

  (* `installPrinters ()` re-installs `Compiler.addPrettyPrinter` hooks for `Graph.t` and `GraphCsr.t`. *)
  val installPrinters : unit -> unit
end
