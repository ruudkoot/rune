(* Structured graph error codes and exceptions for `lib/graph`.

   Area: Mathematics, time, and finance *)
signature GRAPH_ERROR =
sig
  (* Machine-readable classification for graph construction and algorithm failures. *)
  datatype error_code =
      InvalidNode      (* Node identifier is missing, negative, or out of range. *)
    | InvalidEdge      (* Edge identifier is missing, negative, or out of range. *)
    | NegativeCycle    (* A negative-weight cycle prevents shortest-path completion. *)
    | NotPlanar        (* Input graph is non-planar or violates DCEL planarity invariants. *)
    | NotDag           (* Input graph contains a directed cycle where a DAG is required. *)
    | LimitExceeded    (* Graph size or state exceeded configured `GraphLimits.limits`. *)
    | BudgetExceeded   (* Exact solver exhausted its node, step, or pivot budget. *)
    | InvalidArgument  (* Caller supplied an invalid configuration, weight, or dimension. *)

  (* Raised on graph validation, structural precondition, or resource-limit errors. *)
  exception GraphError of {code : error_code, message : string}

  (* `codeToString c` formats `c` as its canonical constructor name.

     Example: `codeToString InvalidNode = "InvalidNode"` *)
  val codeToString : error_code -> string

  (* `format err` formats an error record `{code, message}` as `"<Code>: <message>"`.

     Example: `format {code = NotDag, message = "cycle"} = "NotDag: cycle"` *)
  val format : {code : error_code, message : string} -> string

  (* `fail (c, msg)` raises `GraphError {code = c, message = msg}`.

     Raises: `GraphError` always. *)
  val fail : error_code * string -> 'a
end
