(* Structured error codes and exception helpers for `lib/graph`.

   Implements: GRAPH_ERROR *)
structure GraphError :> GRAPH_ERROR =
struct
  datatype error_code =
      InvalidNode
    | InvalidEdge
    | NegativeCycle
    | NotPlanar
    | NotDag
    | LimitExceeded
    | BudgetExceeded
    | InvalidArgument

  exception GraphError of {code : error_code, message : string}

  fun codeToString InvalidNode = "InvalidNode"
    | codeToString InvalidEdge = "InvalidEdge"
    | codeToString NegativeCycle = "NegativeCycle"
    | codeToString NotPlanar = "NotPlanar"
    | codeToString NotDag = "NotDag"
    | codeToString LimitExceeded = "LimitExceeded"
    | codeToString BudgetExceeded = "BudgetExceeded"
    | codeToString InvalidArgument = "InvalidArgument"

  fun format {code, message} = codeToString code ^ ": " ^ message

  fun fail (code, message) = raise GraphError {code = code, message = message}
end
