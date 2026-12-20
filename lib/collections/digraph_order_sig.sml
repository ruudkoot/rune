(* Iterative stack-safe Tarjan strongly connected components and deterministic topological sort.

   Area: Data structures, binary, and I/O *)
signature DIGRAPH_ORDER =
sig
  (* Result of a topological sort: a dependency-respecting order or a witness cycle. *)
  datatype 'a topo_result =
      TopoOrder of 'a list
    | TopoCycle of 'a list

  (* `sccInt (n, neighbors)` computes Tarjan SCCs on vertices `0 .. n - 1` iteratively.

     Returns `(numComp, compOf)` where component IDs `0 .. numComp - 1` are in reverse
     topological order (if `u -> v` crosses components then `compOf[u] > compOf[v]`).

     Raises: `Domain` if `n < 0`. *)
  val sccInt : int * (int -> int list) -> int * int array

  (* `sccs cmp (nodes, neighbors)` returns strongly connected components in reverse topological order.

     Vertices within each component and independent components are ordered deterministically by `cmp`.

     Example: `length (DigraphOrder.sccs Int.compare ([0, 1], fn 0 => [1] | 1 => [0] | _ => [])) = 1` *)
  val sccs : ('a * 'a -> order) -> 'a list * ('a -> 'a list) -> 'a list list

  (* `topoSortInt (n, neighbors)` computes a deterministic min-index Kahn topological order on `0 .. n - 1`.

     For every directed edge `u -> v`, `u` precedes `v` in `TopoOrder`. Returns `TopoCycle`
     on a directed cycle.

     Raises: `Domain` if `n < 0`. *)
  val topoSortInt : int * (int -> int list) -> int topo_result

  (* `topoSort cmp (nodes, neighbors)` computes a deterministic topological order on general nodes. *)
  val topoSort : ('a * 'a -> order) -> 'a list * ('a -> 'a list) -> 'a topo_result
end
