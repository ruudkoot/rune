(* Graphviz DOT Abstract Syntax Tree.

   Implements: DOT_AST *)
structure DotAst :> DOT_AST =
struct
  datatype id =
      Ident of string
    | Numeral of string
    | Quoted of string
    | Html of string

  datatype compass_pt =
      CompassN | CompassNE | CompassE | CompassSE
    | CompassS | CompassSW | CompassW | CompassNW
    | CompassC | CompassUnderscore

  type port = {
    id : id option,
    compass : compass_pt option
  }

  type node_id = {
    id : id,
    port : port option
  }

  type attr = {
    name : id,
    value : id
  }

  type attr_list = attr list list

  datatype attr_target =
      GraphTarget
    | NodeTarget
    | EdgeTarget

  datatype edge_op =
      DirectedOp
    | UndirectedOp

  datatype graph_kind =
      GraphKind
    | DigraphKind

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

  and edge_endpoint =
      NodeEndpoint of node_id
    | SubgraphEndpoint of subgraph

  and subgraph = Subgraph of {
    id : id option,
    stmts : stmt list
  }

  type graph = {
    strict : bool,
    kind : graph_kind,
    id : id option,
    stmts : stmt list
  }

  fun idValue (Ident s) = s
    | idValue (Numeral s) = s
    | idValue (Quoted s) = s
    | idValue (Html s) = s

  fun idEqual (Html a, Html b) = a = b
    | idEqual (Html _, _) = false
    | idEqual (_, Html _) = false
    | idEqual (a, b) = idValue a = idValue b

  fun compassToString CompassN = "n"
    | compassToString CompassNE = "ne"
    | compassToString CompassE = "e"
    | compassToString CompassSE = "se"
    | compassToString CompassS = "s"
    | compassToString CompassSW = "sw"
    | compassToString CompassW = "w"
    | compassToString CompassNW = "nw"
    | compassToString CompassC = "c"
    | compassToString CompassUnderscore = "_"

  fun compassFromString s =
    case Ascii.toLower s of
      "n" => SOME CompassN
    | "ne" => SOME CompassNE
    | "e" => SOME CompassE
    | "se" => SOME CompassSE
    | "s" => SOME CompassS
    | "sw" => SOME CompassSW
    | "w" => SOME CompassW
    | "nw" => SOME CompassNW
    | "c" => SOME CompassC
    | "_" => SOME CompassUnderscore
    | _ => NONE

  fun flattenAttrs (al : attr_list) : attr list = List.concat al

  fun simpleNode s = {id = Ident s, port = NONE}

  fun attr (k, v) = {name = Ident k, value = v}

  fun emptyGraph kind = {strict = false, kind = kind, id = NONE, stmts = []}
end
