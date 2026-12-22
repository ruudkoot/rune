(* Graphviz DOT Abstract Syntax Tree covering graphs, digraphs, subgraphs,
   chained edges, ports, compass points, attribute statements, and HTML ids.

   Area: Data formats *)
signature DOT_AST =
sig
  (* A DOT identifier token preserving lexical kind. *)
  datatype id =
      Ident of string    (* Unquoted alphanumeric/underscore/UTF-8 identifier. *)
    | Numeral of string  (* Numeric literal such as `42`, `-1.5`, or `.5`. *)
    | Quoted of string   (* Double-quoted DOT string (with `\"` unescaped). *)
    | Html of string     (* Angle-bracketed HTML-like string `<...>` (outer `<>` stripped). *)

  (* Compass point suffix on a node port specification. *)
  datatype compass_pt =
      CompassN | CompassNE | CompassE | CompassSE
    | CompassS | CompassSW | CompassW | CompassNW
    | CompassC | CompassUnderscore

  (* Optional port and compass point attached to a `node_id`. *)
  type port = {
    id : id option,
    compass : compass_pt option
  }

  (* Node reference with optional port/compass suffix. *)
  type node_id = {
    id : id,
    port : port option
  }

  (* Key-value attribute pair `name = value`. *)
  type attr = {
    name : id,
    value : id
  }

  (* Sequence of `[...]` attribute blocks. *)
  type attr_list = attr list list

  (* Target of a default attribute statement (`graph [...]`, `node [...]`, `edge [...]`). *)
  datatype attr_target =
      GraphTarget
    | NodeTarget
    | EdgeTarget

  (* Edge operator (`->` in digraphs, `--` in undirected graphs). *)
  datatype edge_op =
      DirectedOp
    | UndirectedOp

  (* Graph directionality keyword. *)
  datatype graph_kind =
      GraphKind    (* `graph` (undirected). *)
    | DigraphKind  (* `digraph` (directed). *)

  (* A DOT statement inside a graph or subgraph. *)
  datatype stmt =
      NodeStmt of {node : node_id, attrs : attr_list}
    | EdgeStmt of {
        head : edge_endpoint,
        rest : (edge_op * edge_endpoint) list,
        attrs : attr_list
      }
    | AttrStmt of {target : attr_target, attrs : attr_list}
    | GraphAttr of attr
    | SubgraphStmt of subgraph

  (* Endpoint of an edge: either a node reference or an inline subgraph. *)
  and edge_endpoint =
      NodeEndpoint of node_id
    | SubgraphEndpoint of subgraph

  (* Subgraph or cluster block with optional identifier and statements. *)
  and subgraph = Subgraph of {
    id : id option,
    stmts : stmt list
  }

  (* Top-level Graphviz DOT graph. *)
  type graph = {
    strict : bool,
    kind : graph_kind,
    id : id option,
    stmts : stmt list
  }

  (* `idValue id` extracts the underlying string payload of `id`.

     Example: `DotAst.idValue (DotAst.Ident "abc") = "abc"` *)
  val idValue : id -> string

  (* `idEqual (a, b)` tests semantic identifier equality between `a` and `b`.

     `Html` identifiers only match other `Html` identifiers with identical
     content; other identifiers compare by string payload.

     Example: `DotAst.idEqual (DotAst.Ident "a", DotAst.Quoted "a")` *)
  val idEqual : id * id -> bool

  (* `compassToString c` renders `c` as its canonical DOT compass token.

     Example: `DotAst.compassToString DotAst.CompassNW = "nw"` *)
  val compassToString : compass_pt -> string

  (* `compassFromString s` parses a case-insensitive DOT compass point token.

     Example: `DotAst.compassFromString "NE" = SOME DotAst.CompassNE` *)
  val compassFromString : string -> compass_pt option

  (* `flattenAttrs al` concatenates all `[...]` attribute groups in order.

     Example: `length (DotAst.flattenAttrs [[{name = DotAst.Ident "a", value = DotAst.Ident "1"}], []]) = 1` *)
  val flattenAttrs : attr_list -> attr list

  (* `simpleNode s` constructs a `node_id` with `Ident s` and no port.

     Example: `DotAst.idValue (#id (DotAst.simpleNode "n0")) = "n0"` *)
  val simpleNode : string -> node_id

  (* `attr (k, v)` constructs `{name = Ident k, value = v}`.

     Example: `DotAst.idValue (#name (DotAst.attr ("shape", DotAst.Ident "box"))) = "shape"` *)
  val attr : string * id -> attr

  (* `emptyGraph kind` returns a non-strict anonymous empty graph of `kind`.

     Example: `null (#stmts (DotAst.emptyGraph DotAst.DigraphKind))` *)
  val emptyGraph : graph_kind -> graph
end
